import '../enums.dart';
import '../models/exchange_request.dart';

/// Actions available on an exchange request (mirror /requests/<id>/action).
enum RequestAction {
  accept('accept'),
  reject('reject'),
  counterOffer('request_change'),
  acceptCounterOffer('accept_change'),
  rejectCounterOffer('reject_change'),
  markComplete('complete'),
  confirmCompletion('confirm_completion'),
  rejectCompletion('reject_completion');

  const RequestAction(this.webValue);
  final String webValue;
}

/// What a successful transition produces: the updated request state plus the
/// side effects repositories must persist (notifications, system chat message).
class LifecycleOutcome {
  const LifecycleOutcome({
    required this.updated,
    required this.notifications,
    this.systemMessage,
  });

  final ExchangeRequest updated;
  final List<LifecycleNotification> notifications;
  final String? systemMessage;
}

class LifecycleNotification {
  const LifecycleNotification({
    required this.recipientUid,
    required this.message,
    required this.type,
    this.route = '/requests',
  });

  final String recipientUid;
  final String message;
  final NotificationType type;
  final String route;
}

/// Thrown when a transition violates a business rule; [message] is
/// user-facing (mirrors web flash/notice strings).
class LifecycleException implements Exception {
  const LifecycleException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Pure implementation of the exchange-request lifecycle from app.py
/// (routes /requests/send, /send_request, /requests/<id>/action,
/// /requests/<id>/complete-session). All guards live here so they can be
/// exhaustively unit-tested; repositories persist outcomes.
class RequestLifecycle {
  const RequestLifecycle._();

  // ---------------------------------------------------------------- creation

  /// Validate a new exchange request. Returns normally or throws with a
  /// user-facing message (web _create_exchange_request).
  static ExchangeRequest buildNewRequest({
    required String senderUid,
    required String senderName,
    required UserProfileLite receiver,
    required String offeredSkillId,
    required String offeredSkillName,
    required String requestedSkillId,
    required String requestedSkillName,
    required bool blockedEitherDirection,
    required bool activeRequestExistsBetweenPair,
    required bool duplicatePendingExists,
    required String requestId,
    DateTime? now,
  }) {
    if (receiver.uid == senderUid) {
      throw const LifecycleException('You cannot send a request to yourself.');
    }
    if (receiver.isBlocked) {
      throw const LifecycleException('This user is currently unavailable.');
    }
    if (blockedEitherDirection) {
      throw const LifecycleException(
          'You cannot exchange with this user due to a block.');
    }
    if (duplicatePendingExists) {
      throw const LifecycleException(
          'You already have a pending request for this skill exchange.');
    }
    if (activeRequestExistsBetweenPair) {
      throw const LifecycleException(
          'You already have an active exchange request with this user.');
    }
    final ts = now ?? DateTime.now();
    return ExchangeRequest(
      id: requestId,
      senderUid: senderUid,
      receiverUid: receiver.uid,
      senderName: senderName,
      receiverName: receiver.name,
      offeredSkillId: offeredSkillId,
      offeredSkillName: offeredSkillName,
      requestedSkillId: requestedSkillId,
      requestedSkillName: requestedSkillName,
      status: RequestStatus.pending,
      createdAt: ts,
      updatedAt: ts,
      lastActivityAt: ts,
    );
  }

  /// Blocking a user force-rejects all active requests between the pair
  /// (web toggle-block): returns the new status for active requests.
  static RequestStatus forcedRejectionStatus(RequestStatus status) {
    return status.blocksNewRequest ? RequestStatus.rejected : status;
  }

  // ------------------------------------------------------------- transitions

  static bool canPerform(
    ExchangeRequest request,
    RequestAction action,
    String actorUid,
  ) {
    try {
      _validate(request, action, actorUid, counterSkillId: null,
          counterSkillName: null, requireDifferentCounterSkill: false);
      return true;
    } on LifecycleException {
      return false;
    }
  }

  /// Apply [action] as [actorUid]. Throws [LifecycleException] on rule
  /// violations with web-parity messages.
  static LifecycleOutcome apply(
    ExchangeRequest request,
    RequestAction action,
    String actorUid, {
    String? counterSkillId,
    String? counterSkillName,
    bool requireDifferentCounterSkill = true,
    DateTime? now,
  }) {
    final validated = _validate(
      request,
      action,
      actorUid,
      counterSkillId: counterSkillId,
      counterSkillName: counterSkillName,
      requireDifferentCounterSkill: requireDifferentCounterSkill,
    );

    final ts = now ?? DateTime.now();
    switch (action) {
      case RequestAction.accept:
        return _accept(validated, ts);
      case RequestAction.reject:
        return _reject(validated, ts);
      case RequestAction.counterOffer:
        return _counter(validated, counterSkillId!, counterSkillName!, ts);
      case RequestAction.acceptCounterOffer:
        return _acceptCounter(validated, ts);
      case RequestAction.rejectCounterOffer:
        return _rejectCounter(validated, ts);
      case RequestAction.markComplete:
        return _completeHandshake(validated, actorUid, ts,
            fromAwaiting: false);
      case RequestAction.confirmCompletion:
        return _completeHandshake(validated, actorUid, ts,
            fromAwaiting: true);
      case RequestAction.rejectCompletion:
        return _rejectCompletion(validated, actorUid, ts);
    }
  }

  static ExchangeRequest _validate(
    ExchangeRequest request,
    RequestAction action,
    String actorUid, {
    String? counterSkillId,
    String? counterSkillName,
    bool requireDifferentCounterSkill = true,
  }) {
    if (!request.involves(actorUid)) {
      throw const LifecycleException(
          'You are not a participant in this exchange.');
    }
    switch (action) {
      case RequestAction.accept:
      case RequestAction.reject:
      case RequestAction.counterOffer:
        if (actorUid != request.receiverUid) {
          throw const LifecycleException('Only the recipient can do that.');
        }
        if (request.status != RequestStatus.pending) {
          throw const LifecycleException(
              'This request is no longer pending.');
        }
        if (action == RequestAction.counterOffer) {
          if (counterSkillId == null || counterSkillName == null) {
            throw const LifecycleException('Choose a skill to counter with.');
          }
          if (requireDifferentCounterSkill &&
              counterSkillId == request.offeredSkillId) {
            // Web parity: countering with the same skill is just accepting.
            throw const LifecycleException(
                'That is the same skill being offered — use Accept instead.');
          }
        }
      case RequestAction.acceptCounterOffer:
      case RequestAction.rejectCounterOffer:
        if (actorUid != request.senderUid) {
          throw const LifecycleException(
              'Only the sender can respond to a counter-offer.');
        }
        if (request.status != RequestStatus.countered) {
          throw const LifecycleException(
              'This request has no counter-offer to respond to.');
        }
        if (action == RequestAction.acceptCounterOffer &&
            (request.finalOfferedSkillId == null ||
                request.finalOfferedSkillId!.isEmpty)) {
          throw const LifecycleException(
              'This counter-offer is incomplete and cannot be accepted.');
        }
      case RequestAction.markComplete:
        if (!request.status.isAcceptedLike) {
          throw const LifecycleException(
              'The exchange must be accepted before it can be completed.');
        }
      case RequestAction.confirmCompletion:
        if (request.status != RequestStatus.awaitingConfirmation) {
          throw const LifecycleException(
              'There is no completion to confirm.');
        }
      case RequestAction.rejectCompletion:
        if (request.status != RequestStatus.awaitingConfirmation) {
          throw const LifecycleException(
              'There is no completion to reject.');
        }
    }
    return request;
  }

  // -------------------------------------------------------- transition impls

  static LifecycleOutcome _accept(ExchangeRequest r, DateTime ts) {
    final updated = r.copyWith(
      status: RequestStatus.accepted,
      finalOfferedSkillId: r.offeredSkillId,
      finalOfferedSkillName: r.offeredSkillName,
      finalRequestedSkillId: r.requestedSkillId,
      finalRequestedSkillName: r.requestedSkillName,
      isCompletedBySender: false,
      isCompletedByReceiver: false,
      senderConfirmed: false,
      receiverConfirmed: false,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: r.senderUid,
          message:
              '${r.receiverName} accepted your skill exchange request.',
          type: NotificationType.request,
        ),
      ],
    );
  }

  static LifecycleOutcome _reject(ExchangeRequest r, DateTime ts) {
    final updated = r.copyWith(
      status: RequestStatus.rejected,
      isCompletedBySender: false,
      isCompletedByReceiver: false,
      senderConfirmed: false,
      receiverConfirmed: false,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: r.senderUid,
          message:
              '${r.receiverName} rejected your skill exchange request.',
          type: NotificationType.request,
        ),
      ],
    );
  }

  static LifecycleOutcome _counter(
    ExchangeRequest r,
    String counterSkillId,
    String counterSkillName,
    DateTime ts,
  ) {
    // Receiver proposes a different skill from the sender's offered list;
    // what the sender asked for cannot change (web request_change).
    final updated = r.copyWith(
      status: RequestStatus.countered,
      finalOfferedSkillId: counterSkillId,
      finalOfferedSkillName: counterSkillName,
      finalRequestedSkillId: r.requestedSkillId,
      finalRequestedSkillName: r.requestedSkillName,
      isCompletedBySender: false,
      isCompletedByReceiver: false,
      senderConfirmed: false,
      receiverConfirmed: false,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: r.senderUid,
          message:
              '${r.receiverName} proposed $counterSkillName instead. Review the counter-offer.',
          type: NotificationType.request,
        ),
      ],
    );
  }

  static LifecycleOutcome _acceptCounter(ExchangeRequest r, DateTime ts) {
    final updated = r.copyWith(
      status: RequestStatus.accepted,
      finalRequestedSkillId: r.requestedSkillId,
      finalRequestedSkillName: r.requestedSkillName,
      isCompletedBySender: false,
      isCompletedByReceiver: false,
      senderConfirmed: false,
      receiverConfirmed: false,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: r.receiverUid,
          message: '${r.senderName} accepted your counter-offer.',
          type: NotificationType.request,
        ),
      ],
    );
  }

  static LifecycleOutcome _rejectCounter(ExchangeRequest r, DateTime ts) {
    final updated = r.copyWith(
      status: RequestStatus.rejected,
      finalOfferedSkillId: '',
      finalOfferedSkillName: '',
      finalRequestedSkillId: '',
      finalRequestedSkillName: '',
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: r.receiverUid,
          message: '${r.senderName} rejected your counter-offer.',
          type: NotificationType.request,
        ),
      ],
    );
  }

  /// Shared "complete" / "confirm_completion" handshake: set own flags; when
  /// both sides confirm → completed, otherwise awaiting_confirmation.
  static LifecycleOutcome _completeHandshake(
    ExchangeRequest r,
    String actorUid,
    DateTime ts, {
    required bool fromAwaiting,
  }) {
    final isSender = actorUid == r.senderUid;
    final senderConfirmed = isSender ? true : r.senderConfirmed;
    final receiverConfirmed = isSender ? r.receiverConfirmed : true;
    final bothConfirmed = senderConfirmed && receiverConfirmed;
    final otherUid = isSender ? r.receiverUid : r.senderUid;
    final otherName = isSender ? r.receiverName : r.senderName;

    if (bothConfirmed) {
      final updated = r.copyWith(
        status: RequestStatus.completed,
        isCompletedBySender: true,
        isCompletedByReceiver: true,
        senderConfirmed: true,
        receiverConfirmed: true,
        sessionCompletedAt: r.sessionCompletedAt ?? ts,
        updatedAt: ts,
        lastActivityAt: ts,
      );
      return LifecycleOutcome(
        updated: updated,
        notifications: [
          LifecycleNotification(
            recipientUid: r.senderUid,
            message:
                'Your exchange with ${r.receiverName} is now completed. Leave a review!',
            type: NotificationType.completionConfirmation,
            route: '/requests/${r.id}/rate',
          ),
          LifecycleNotification(
            recipientUid: r.receiverUid,
            message:
                'Your exchange with ${r.senderName} is now completed. Leave a review!',
            type: NotificationType.completionConfirmation,
            route: '/requests/${r.id}/rate',
          ),
        ],
      );
    }

    final updated = r.copyWith(
      status: RequestStatus.awaitingConfirmation,
      isCompletedBySender: isSender ? true : r.isCompletedBySender,
      isCompletedByReceiver: isSender ? r.isCompletedByReceiver : true,
      senderConfirmed: senderConfirmed,
      receiverConfirmed: receiverConfirmed,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: otherUid,
          message:
              '$otherName marked your exchange as completed. Please confirm.',
          type: NotificationType.completionConfirmation,
        ),
      ],
    );
  }

  static LifecycleOutcome _rejectCompletion(
    ExchangeRequest r,
    String actorUid,
    DateTime ts,
  ) {
    final isSender = actorUid == r.senderUid;
    final otherUid = isSender ? r.receiverUid : r.senderUid;
    final myName = isSender ? r.senderName : r.receiverName;
    final updated = r.copyWith(
      status: RequestStatus.accepted,
      isCompletedBySender: false,
      isCompletedByReceiver: false,
      senderConfirmed: false,
      receiverConfirmed: false,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      notifications: [
        LifecycleNotification(
          recipientUid: otherUid,
          message:
              '$myName rejected the completion confirmation. The exchange is active again.',
          type: NotificationType.completionConfirmation,
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- session

  /// Auto-terminate stale exchanges (web apply_auto_expire_exchange_sessions):
  /// accepted/awaiting with no activity for 30 days → terminated.
  static ExchangeRequest? autoTerminateIfStale(
    ExchangeRequest r,
    DateTime now, {
    bool enabled = true,
  }) {
    if (!enabled) return null;
    if (r.status != RequestStatus.accepted &&
        r.status != RequestStatus.awaitingConfirmation) {
      return null;
    }
    if (r.sessionCompletedAt != null) return null;
    final last = r.effectiveLastActivity;
    if (last == null) return null;
    if (now.difference(last).inDays < 30) return null;
    return r.copyWith(
      status: RequestStatus.terminated,
      sessionCompletedAt: now,
      senderLastPingAt: _clear,
      receiverLastPingAt: _clear,
      updatedAt: now,
      lastActivityAt: now,
    );
  }

  static final DateTime _clear = DateTime.fromMillisecondsSinceEpoch(0);

  /// Ensure a Jitsi session room/link exists (using public unmoderated server).
  static ({String room, String link}) ensureSessionLink(String requestId) {
    final room = 'skillswap-exchange-$requestId';
    return (room: room, link: 'https://jitsi.riot.im/$room');
  }

  /// Session scheduling (web /requests/<id>/schedule-session): allowed only
  /// before acceptance (pending/countered); initial proposal by the sender;
  /// acceptor must differ from proposer; datetime must be in the future.
  static ExchangeRequest scheduleProposal(
    ExchangeRequest r,
    String actorUid,
    DateTime proposedAt,
  ) {
    if (r.status != RequestStatus.pending && r.status != RequestStatus.countered) {
      throw const LifecycleException(
          'Sessions can only be scheduled before the exchange is accepted.');
    }
    if (!r.involves(actorUid)) {
      throw const LifecycleException(
          'You are not a participant in this exchange.');
    }
    if (proposedAt.isBefore(DateTime.now())) {
      throw const LifecycleException(
          'The proposed session time must be in the future.');
    }
    final hasProposal = r.sessionScheduledFor != null;
    final confirmed = r.sessionConfirmedAt != null;
    if (!hasProposal && !confirmed && actorUid != r.senderUid) {
      throw const LifecycleException(
          'Only the sender can propose the first session time.');
    }
    return r.copyWith(
      sessionScheduledFor: proposedAt,
      sessionProposedBy: actorUid,
      sessionConfirmedAt: DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.now(),
    );
  }

  static ExchangeRequest acceptSchedule(ExchangeRequest r, String actorUid) {
    if (r.sessionScheduledFor == null || r.sessionProposedBy == null) {
      throw const LifecycleException(
          'There is no session proposal to accept.');
    }
    if (actorUid == r.sessionProposedBy) {
      throw const LifecycleException(
          'You proposed this session time — waiting for the other participant.');
    }
    if (!r.involves(actorUid)) {
      throw const LifecycleException(
          'You are not a participant in this exchange.');
    }
    return r.copyWith(
      sessionConfirmedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }

  /// Session entry/complete rule: complete requires the session to have
  /// started (sessionStartedAt set) and status accepted/awaiting.
  static void ensureSessionCompletable(ExchangeRequest r) {
    if (!r.status.isAcceptedLike) {
      throw const LifecycleException(
          'The exchange must be accepted to manage its session.');
    }
    if (r.sessionStartedAt == null) {
      throw const LifecycleException('Session is not active yet.');
    }
  }

  static LifecycleOutcome completeSession(ExchangeRequest r, DateTime ts) {
    ensureSessionCompletable(r);
    final updated = r.copyWith(
      status: RequestStatus.completed,
      isCompletedBySender: true,
      isCompletedByReceiver: true,
      senderConfirmed: true,
      receiverConfirmed: true,
      sessionCompletedAt: ts,
      senderLastPingAt: _clear,
      receiverLastPingAt: _clear,
      updatedAt: ts,
      lastActivityAt: ts,
    );
    return LifecycleOutcome(
      updated: updated,
      systemMessage: 'Session marked as completed.',
      notifications: [
        LifecycleNotification(
          recipientUid: r.senderUid,
          message:
              'Exchange session with ${r.receiverName} was completed. Leave a review!',
          type: NotificationType.completionConfirmation,
          route: '/requests/${r.id}/rate',
        ),
        LifecycleNotification(
          recipientUid: r.receiverUid,
          message:
              'Exchange session with ${r.senderName} was completed. Leave a review!',
          type: NotificationType.completionConfirmation,
          route: '/requests/${r.id}/rate',
        ),
      ],
    );
  }
}

/// Minimal receiver shape used by creation guards (avoids importing the full
/// profile model into every call site).
class UserProfileLite {
  const UserProfileLite({required this.uid, required this.name, this.isBlocked = false});

  final String uid;
  final String name;
  final bool isBlocked;
}
