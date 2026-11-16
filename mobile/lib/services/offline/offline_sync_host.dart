import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/logic/request_lifecycle.dart';
import '../../domain/models/skill.dart';
import '../repository_providers.dart';
import 'offline_queue.dart';

/// Mount once (inside the signed-in shell). Replays queued writes when the
/// device comes back online, when the app resumes, and right after sign-in.
///
/// Renders nothing — it is a behaviour host, not a widget.
class OfflineSyncHost extends ConsumerStatefulWidget {
  const OfflineSyncHost({super.key, this.child});

  final Widget? child;

  @override
  ConsumerState<OfflineSyncHost> createState() => _OfflineSyncHostState();
}

class _OfflineSyncHostState extends ConsumerState<OfflineSyncHost>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  bool _flushing = false;
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      final offline = results.contains(ConnectivityResult.none);
      if (_wasOffline && !offline) _flush();
      _wasOffline = offline;
    });
    // A queue may already hold actions from the previous session.
    WidgetsBinding.instance.addPostFrameCallback((_) => _flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivity?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _flush();
  }

  Future<void> _flush() async {
    if (_flushing) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    _flushing = true;
    try {
      final delivered = await OfflineQueue.flush(
        handler: (action) => _deliver(action, uid),
      );
      if (!mounted || delivered == 0) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(delivered == 1
              ? 'Sent 1 queued action.'
              : 'Sent $delivered queued actions.'),
        ));
    } finally {
      _flushing = false;
    }
  }

  /// Returns true when the action is done with (delivered or permanently
  /// rejected) and false when it should be retried later.
  Future<bool> _deliver(PendingAction action, String uid) async {
    // Never replay another account's queued work.
    if (action.payload['uid'] != uid) return true;

    switch (action.kind) {
      case 'exchange_request':
        try {
          final receiver = await ref
              .read(userRepositoryProvider)
              .getUser(action.payload['receiverUid'] as String);
          if (receiver == null) return true; // account gone — drop
          await ref.read(requestsRepositoryProvider).sendRequest(
                myUid: uid,
                receiver: receiver,
                offeredSkill: _skill(
                  action.payload['teachSkillId'] as String,
                  action.payload['teachSkillName'] as String,
                ),
                requestedSkill: _skill(
                  action.payload['receiveSkillId'] as String,
                  action.payload['receiveSkillName'] as String,
                ),
              );
          return true;
        } on Failure catch (e) {
          // Network problems keep the action; business rejections (blocked,
          // duplicate, skill removed) never will succeed — drop them.
          return !_isRetryable(e);
        } on LifecycleException {
          return true; // duplicate/blocked by business rules — never retry
        } catch (_) {
          return false;
        }

      case 'chat_message':
        try {
          await ref.read(chatRepositoryProvider).sendMessage(
                myUid: uid,
                otherUid: action.payload['otherUid'] as String,
                text: action.payload['text'] as String?,
              );
          return true;
        } on Failure catch (e) {
          return !_isRetryable(e);
        } catch (_) {
          return false;
        }

      default:
        return true; // unknown kind — do not block the queue
    }
  }

  static bool _isRetryable(Failure failure) =>
      failure is NetworkFailure || failure is UnavailableFailure;

  static UserSkill _skill(String id, String nameUpper) => UserSkill(
        uid: '',
        skillId: id,
        skillNameUpper: nameUpper,
        kind: SkillKind.offered,
      );

  @override
  Widget build(BuildContext context) => widget.child ?? const SizedBox.shrink();
}
