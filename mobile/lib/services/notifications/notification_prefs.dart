import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/enums.dart';

/// Per-type notification mutes, persisted locally. Muted types are hidden
/// from the feed, excluded from the unread badge, and not pushed while the
/// app is closed. 'system' notifications (admin broadcasts) are always on.
final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsController, Set<NotificationType>>(
        NotificationPrefsController.new);

class NotificationPrefsController extends Notifier<Set<NotificationType>> {
  static const _key = 'skillswap_muted_notif_types';

  static const _mutable = [
    NotificationType.request,
    NotificationType.completionConfirmation,
    NotificationType.rating,
    NotificationType.announcement,
  ];

  @override
  Set<NotificationType> build() {
    Future(() async {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_key) ?? const [];
      final muted = {
        for (final raw in stored)
          NotificationType.values.firstWhere(
            (t) => t.value == raw,
            orElse: () => NotificationType.system,
          ),
      }..remove(NotificationType.system);
      if (muted.isEmpty) return;
      if (!setEquals(muted, state)) state = muted;
    });
    return const {};
  }

  Future<void> toggle(NotificationType type) async {
    if (!_mutable.contains(type)) return;
    final next = {...state};
    next.contains(type) ? next.remove(type) : next.add(type);
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [for (final t in next) t.value]);
  }

  bool isMuted(NotificationType type) => state.contains(type);
}

/// Direct chat messages notification preference.
final chatNotifPrefProvider =
    NotifierProvider<ChatNotifPrefController, bool>(
        ChatNotifPrefController.new);

class ChatNotifPrefController extends Notifier<bool> {
  static const _key = 'skillswap_chat_notifs_enabled';

  @override
  bool build() {
    Future(() async {
      final prefs = await SharedPreferences.getInstance();
      final val = prefs.getBool(_key) ?? true;
      if (state != val) state = val;
    });
    return true; // enabled by default
  }

  Future<void> toggle() async {
    final next = !state;
    state = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, next);
  }
}

/// Same store read from non-widget contexts (e.g. the push relay).
class NotificationPrefs {
  static Future<Set<NotificationType>> muted() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(NotificationPrefsController._key) ?? const [];
    return {
      for (final raw in stored)
        NotificationType.values.firstWhere(
          (t) => t.value == raw,
          orElse: () => NotificationType.system,
        ),
    }..remove(NotificationType.system);
  }
}
