import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../firebase/firebase_bootstrap.dart';
import 'web_notification_helper.dart';

/// Service responsible for delivering notifications to the system tray / notification drawer
/// on Android, iOS, and Web (browser notifications) so users are notified even when not in the app.
class DrawerNotificationService {
  DrawerNotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      _notifSubscription;
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
      _chatSubscription;

  static final Set<String> _seenNotifIds = <String>{};
  static final Map<String, String> _lastSeenMessages = <String, String>{};
  static bool _initialNotifsLoaded = false;
  static bool _initialChatsLoaded = false;

  /// Initialize local notification plugin, request permissions, and create high-priority channels.
  static Future<void> init() async {
    if (_initialized) return;
    try {
      if (!kIsWeb) {
        const androidSettings =
            AndroidInitializationSettings('@mipmap/ic_launcher');
        const darwinSettings = DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );
        const settings = InitializationSettings(
          android: androidSettings,
          iOS: darwinSettings,
          macOS: darwinSettings,
        );

        await _plugin.initialize(settings);

        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        if (androidPlugin != null) {
          // Request Android 13+ POST_NOTIFICATIONS permission
          await androidPlugin.requestNotificationsPermission();

          // High-priority notification channels
          await androidPlugin.createNotificationChannel(
            const AndroidNotificationChannel(
              'skillswap_alerts',
              'SkillSwap Updates',
              description: 'Skill swap requests, reviews, and platform announcements',
              importance: Importance.max,
              playSound: true,
              enableVibration: true,
            ),
          );
          await androidPlugin.createNotificationChannel(
            const AndroidNotificationChannel(
              'skillswap_messages',
              'Direct Messages',
              description: 'Incoming peer chat messages',
              importance: Importance.max,
              playSound: true,
              enableVibration: true,
            ),
          );
        }
      } else {
        await requestWebNotificationPermission();
      }
      _initialized = true;
    } catch (e) {
      debugPrint('DrawerNotificationService init warning: $e');
    }
  }

  /// Show a drawer notification immediately (works across Android, iOS, and Web).
  static Future<void> showNotification({
    int? id,
    required String title,
    required String body,
    String? payload,
    String channelId = 'skillswap_alerts',
  }) async {
    try {
      final notifId = id ?? (DateTime.now().millisecondsSinceEpoch & 0x7fffffff);
      if (kIsWeb) {
        showWebNotification(title: title, body: body);
      } else {
        final androidDetails = AndroidNotificationDetails(
          channelId,
          channelId == 'skillswap_messages' ? 'Direct Messages' : 'SkillSwap Updates',
          channelDescription: 'Exchange requests, messages, and platform alerts',
          importance: Importance.max,
          priority: Priority.high,
          showWhen: true,
          playSound: true,
          enableVibration: true,
          icon: '@mipmap/ic_launcher',
        );
        const darwinDetails = DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        );

        await _plugin.show(
          notifId,
          title,
          body,
          NotificationDetails(
            android: androidDetails,
            iOS: darwinDetails,
            macOS: darwinDetails,
          ),
          payload: payload,
        );
      }
    } catch (e) {
      debugPrint('Error showing drawer notification: $e');
    }
  }

  /// Start background/realtime listeners on Firestore for the signed-in user.
  /// Delivers incoming notifications and chat messages straight to the notification drawer.
  static void startListening(FirebaseBootstrap bootstrap, String myUid) {
    stopListening();
    if (myUid.isEmpty) return;

    _initialNotifsLoaded = false;
    _initialChatsLoaded = false;
    _seenNotifIds.clear();
    _lastSeenMessages.clear();

    final db = bootstrap.firestore;

    // 1. Listen for new notifications
    _notifSubscription = db
        .collection('notifications')
        .where('uid', isEqualTo: myUid)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .listen((snap) {
      if (!_initialNotifsLoaded) {
        // Record existing unread docs so we only notify on newly arrived ones
        for (final doc in snap.docs) {
          _seenNotifIds.add(doc.id);
        }
        _initialNotifsLoaded = true;
        return;
      }

      for (final doc in snap.docs) {
        if (!_seenNotifIds.contains(doc.id)) {
          _seenNotifIds.add(doc.id);
          final data = doc.data();
          final type = data['notifType'] as String? ?? 'system';
          final message = data['message'] as String? ?? '';
          final route = data['route'] as String? ?? '/notifications';

          final title = switch (type) {
            'announcement' => '📢 Platform Announcement',
            'request' => '🔄 Exchange Request',
            'rating' => '⭐ New Review Received',
            'badge' => '🏆 Achievement Unlocked',
            _ => 'SkillSwap Notification',
          };

          showNotification(
            id: doc.id.hashCode & 0x7fffffff,
            title: title,
            body: message,
            payload: route,
            channelId: 'skillswap_alerts',
          );
        }
      }
    }, onError: (Object e) {
      debugPrint('Drawer notification listener error: $e');
    });

    // 2. Listen for incoming direct messages in conversations
    _chatSubscription = db
        .collection('conversations')
        .where('participants', arrayContains: myUid)
        .snapshots()
        .listen((snap) {
      if (!_initialChatsLoaded) {
        for (final doc in snap.docs) {
          final data = doc.data();
          final lastSender = data['lastMessageSenderUid'] as String? ?? '';
          final preview = data['lastMessagePreview'] as String? ?? '';
          _lastSeenMessages[doc.id] = '$lastSender:$preview';
        }
        _initialChatsLoaded = true;
        return;
      }

      for (final doc in snap.docs) {
        final data = doc.data();
        final lastSender = data['lastMessageSenderUid'] as String? ?? '';
        final preview = data['lastMessagePreview'] as String? ?? '';
        final key = '$lastSender:$preview';

        // Check if there is a new message from the other user
        if (lastSender.isNotEmpty &&
            lastSender != myUid &&
            preview.isNotEmpty &&
            _lastSeenMessages[doc.id] != key) {
          _lastSeenMessages[doc.id] = key;

          // Check if unread for myUid
          final participants = (data['participants'] as List?)?.cast<String>() ?? [];
          final isA = participants.isNotEmpty && participants[0] == myUid;
          final unread = isA
              ? (data['unreadByA'] as num?)?.toInt() ?? 0
              : (data['unreadByB'] as num?)?.toInt() ?? 0;

          if (unread > 0) {
            showNotification(
              id: doc.id.hashCode & 0x7fffffff,
              title: '💬 New Message',
              body: preview,
              payload: '/chat/$lastSender',
              channelId: 'skillswap_messages',
            );
          }
        }
      }
    }, onError: (Object e) {
      debugPrint('Drawer chat listener error: $e');
    });
  }

  /// Stop and cancel active subscriptions (e.g. on sign out).
  static void stopListening() {
    _notifSubscription?.cancel();
    _notifSubscription = null;
    _chatSubscription?.cancel();
    _chatSubscription = null;
  }
}
