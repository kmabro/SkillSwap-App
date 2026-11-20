import 'drawer_notification_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as flutter_local_notifications;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;

import '../../core/widgets/overlay_banners.dart';
import '../firebase/firebase_bootstrap.dart';

/// FCM client plumbing: permission, token registration on the user's doc
/// (so a server/Cloud Function can dispatch pushes later), and foreground
/// messages routed into the in-app banner system.
///
/// NOTE: sending pushes when the app is closed requires a server-side
/// dispatcher (Cloud Functions on Blaze, or the Flask backend) reading the
/// `fcmToken` this service stores.
class PushService {
  PushService._();

  static bool _initialized = false;

  /// Best-effort init — push is an enhancement, never a startup blocker.
  static Future<void> init(FirebaseBootstrap bootstrap) async {
    if (_initialized) return;
    _initialized = true;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true, badge: true, sound: true,
      );

      // Create the channel the proxy's pushes target (Android 8+): without
      // it FCM falls back to a silent default channel. Best-effort — the
      // flutter_local_notifications plugin knows how to create channels.
      try {
        final androidPlugin = flutter_local_notifications
            .FlutterLocalNotificationsPlugin()
            .resolvePlatformSpecificImplementation<
                flutter_local_notifications.AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.createNotificationChannel(
          const flutter_local_notifications.AndroidNotificationChannel(
            'skillswap_default',
            'Messages',
            description: 'Exchange requests, messages and updates',
            importance: flutter_local_notifications.Importance.high,
          ),
        );
      } catch (_) {}

      // NOTE: no onBackgroundMessage registration. Our pushes use
      // notification payloads, which Android displays in the system tray
      // automatically when the app is closed — registering a background
      // handler only spawned extra Flutter engines per message (main-thread
      // ANRs on startup, seen in device logs). Foreground pushes still go
      // through onMessage below.
      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        final title = notification?.title ?? 'SkillSwap';
        final body = notification?.body ?? message.data['message'] ?? '';
        inAppBannerProvider.value = BannerRequest(
          title: title,
          message: body,
          icon: Icons.notifications_active_outlined,
        );
        DrawerNotificationService.showNotification(
          title: title,
          body: body,
          payload: message.data['route'] as String?,
        );
      });

      final db = bootstrap.firestore;
      Future<void> saveToken(String? token) async {
        final uid = bootstrap.auth.currentUser?.uid;
        if (token == null || token.isEmpty || uid == null) return;
        await db.collection('users').doc(uid).set(
            {'fcmToken': token}, SetOptions(merge: true));
      }

      await saveToken(await messaging.getToken());
      messaging.onTokenRefresh.listen(saveToken);
    } catch (e) {
      debugPrint('Push init skipped: $e');
    }
  }
}

