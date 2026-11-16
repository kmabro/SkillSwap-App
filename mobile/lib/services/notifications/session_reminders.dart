import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/exchange_request.dart';

/// Local (on-device) reminders for scheduled sessions: fires 15 minutes
/// before a confirmed session time — works fully offline, no server needed.
class LocalReminders {
  LocalReminders._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('Local reminders init skipped: $e');
    }
  }

  /// Sync the reminder for one exchange: schedule when a session time is
  /// confirmed in the future, cancel otherwise. Idempotent per request.
  static Future<void> syncFor(ExchangeRequest request) async {
    if (!_initialized) return;
    final id = request.id.hashCode & 0x7fffffff;
    try {
      final scheduled = request.sessionScheduledFor;
      final confirmed = request.sessionConfirmedAt;
      final active = scheduled != null &&
          scheduled.isAfter(DateTime.now()) &&
          (confirmed != null || request.status.isAcceptedLike);

      if (!active) {
        await _plugin.cancel(id);
        // Accepted but never scheduled → weekly practice nudge instead.
        if (request.status.isAcceptedLike &&
            request.sessionCompletedAt == null) {
          await _scheduleWeeklyNudge(request);
        } else {
          await _plugin.cancel(id + 1);
        }
        return;
      }
      // A session got scheduled — the weekly nudge is no longer needed.
      await _plugin.cancel(id + 1);

      // Remind 15 minutes before; if that's already past, remind in 10 s.
      var when = scheduled.subtract(const Duration(minutes: 15));
      if (!when.isAfter(DateTime.now())) {
        when = DateTime.now().add(const Duration(seconds: 10));
      }

      await _plugin.zonedSchedule(
        id,
        'SkillSwap session soon',
        'Your ${request.effectiveOfferedSkillName} ⇄ '
        '${request.effectiveRequestedSkillName} session starts soon.',
        tz.TZDateTime.from(when, tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'skillswap_sessions',
            'Session reminders',
            channelDescription: 'Reminders before scheduled exchange sessions',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('Reminder sync skipped: $e');
    }
  }

  /// Weekly "let's plan a session" nudge while an accepted exchange is
  /// waiting for a scheduled time. Cancels itself once a time is set (see
  /// syncFor) or the exchange ends.
  static Future<void> _scheduleWeeklyNudge(ExchangeRequest request) async {
    try {
      final nudgeId = (request.id.hashCode & 0x7fffffff) + 1;
      await _plugin.zonedSchedule(
        nudgeId,
        'Keep the momentum going',
        'You and your partner have not scheduled a session yet — pick a '
            'time for your ${request.effectiveOfferedSkillName} exchange.',
        tz.TZDateTime.from(
            DateTime.now().add(const Duration(days: 2)), tz.local),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'skillswap_practice',
            'Practice reminders',
            channelDescription: 'Weekly nudges for exchanges without a '
                'scheduled session',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (e) {
      debugPrint('Practice nudge skipped: $e');
    }
  }
}
