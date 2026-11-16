import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// True when [error] looks like a connectivity problem rather than a business
/// rejection. Firestore reports these as `FirebaseException` with an
/// `unavailable` / `network-request-failed` code (transactions cannot be
/// queued locally the way plain writes can, which is why the app needs its own
/// queue for them).
bool isOfflineError(Object error) {
  final text = error.toString().toLowerCase();
  return text.contains('unavailable') ||
      text.contains('network') ||
      text.contains('offline') ||
      text.contains('connection') ||
      text.contains('timeout') ||
      text.contains('deadline') ||
      text.contains('socket');
}

/// A write that could not reach Firestore because the device was offline.
///
/// Stored in SharedPreferences (survives app restarts) and replayed in order
/// once connectivity returns.
class PendingAction {
  const PendingAction({
    required this.id,
    required this.kind,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
  });

  final String id;

  /// `exchange_request` | `chat_message`.
  final String kind;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int attempts;

  PendingAction withAttempt() => PendingAction(
        id: id,
        kind: kind,
        payload: payload,
        createdAt: createdAt,
        attempts: attempts + 1,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
        'attempts': attempts,
      };

  static PendingAction? fromJson(Map<String, dynamic> map) {
    final id = map['id'];
    final kind = map['kind'];
    final payload = map['payload'];
    if (id is! String || kind is! String || payload is! Map) return null;
    return PendingAction(
      id: id,
      kind: kind,
      payload: Map<String, dynamic>.from(payload),
      createdAt:
          DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Durable queue of writes made while offline.
///
/// Deliberately dumb: it persists and orders; replaying is the caller's job
/// (see `OfflineSyncHost`), because only that layer knows the repositories.
class OfflineQueue {
  OfflineQueue._();

  static const _key = 'skillswap_offline_queue_v1';

  /// Actions that will never succeed on retry (validation, permission,
  /// blocked account) are dropped instead of retried forever.
  static const maxAttempts = 3;

  /// Live count for the offline bar.
  static final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);

  static List<PendingAction> _items = const [];
  static Future<void>? _loading;

  static Future<void> _ensureLoaded() {
    return _loading ??= () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getStringList(_key) ?? const [];
        _items = raw.map(_decode).whereType<PendingAction>().toList();
      } catch (e) {
        debugPrint('OfflineQueue load skipped: $e');
        _items = const [];
      }
      pendingCount.value = _items.length;
    }();
  }

  static PendingAction? _decode(String entry) {
    try {
      final decoded = jsonDecode(entry);
      if (decoded is Map<String, dynamic>) return PendingAction.fromJson(decoded);
      if (decoded is Map) {
        return PendingAction.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _persist() async {
    pendingCount.value = _items.length;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _key,
        [for (final action in _items) jsonEncode(action.toJson())],
      );
    } catch (e) {
      debugPrint('OfflineQueue persist skipped: $e');
    }
  }

  /// Queues [payload] for later. Returns the stored action.
  static Future<PendingAction> add(
    String kind,
    Map<String, dynamic> payload,
  ) async {
    await _ensureLoaded();
    final action = PendingAction(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      kind: kind,
      payload: payload,
      createdAt: DateTime.now(),
    );
    _items = [..._items, action];
    await _persist();
    return action;
  }

  /// Snapshot of the queue, oldest first.
  static Future<List<PendingAction>> all() async {
    await _ensureLoaded();
    return List.unmodifiable(_items);
  }

  static Future<void> remove(String id) async {
    await _ensureLoaded();
    _items = _items.where((a) => a.id != id).toList();
    await _persist();
  }

  static Future<void> _replace(PendingAction action) async {
    _items = [
      for (final a in _items) if (a.id == action.id) action else a,
    ];
    await _persist();
  }

  /// Replays every queued action with [handler].
  ///
  /// [handler] returns true when the action was delivered, false when it
  /// should be retried later. Throwing is treated as "retry", except for
  /// actions that have exhausted [maxAttempts], which are dropped so one bad
  /// payload can never block the queue forever.
  static Future<int> flush(
      {required Future<bool> Function(PendingAction action) handler}) async {
    await _ensureLoaded();
    if (_items.isEmpty) return 0;
    var delivered = 0;
    for (final action in List<PendingAction>.from(_items)) {
      bool ok;
      try {
        ok = await handler(action);
      } catch (e) {
        debugPrint('Offline replay failed (${action.kind}): $e');
        ok = false;
      }
      if (ok) {
        delivered++;
        await remove(action.id);
        continue;
      }
      final retried = action.withAttempt();
      if (retried.attempts >= maxAttempts) {
        await remove(action.id);
      } else {
        await _replace(retried);
      }
    }
    return delivered;
  }

  /// Test/QA helper.
  static Future<void> clear() async {
    await _ensureLoaded();
    _items = const [];
    await _persist();
  }
}
