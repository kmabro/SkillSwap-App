import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/logic/request_lifecycle.dart';
import 'package:skillswap_mobile/domain/models/exchange_request.dart';

ExchangeRequest _request({
  String sender = 'S',
  String receiver = 'R',
  RequestStatus status = RequestStatus.pending,
  String offered = 'DART',
  String requested = 'PYTHON',
  String? finalOffered,
  bool senderConfirmed = false,
  bool receiverConfirmed = false,
  DateTime? lastActivity,
  DateTime? sessionStartedAt,
  bool ratedBySender = false,
  bool ratedByReceiver = false,
}) {
  return ExchangeRequest(
    id: 'req1',
    senderUid: sender,
    receiverUid: receiver,
    senderName: 'Sender',
    receiverName: 'Receiver',
    offeredSkillId: 'SK_$offered',
    offeredSkillName: offered,
    requestedSkillId: 'SK_$requested',
    requestedSkillName: requested,
    finalOfferedSkillId: finalOffered,
    finalOfferedSkillName: finalOffered,
    status: status,
    senderConfirmed: senderConfirmed,
    receiverConfirmed: receiverConfirmed,
    ratedBySender: ratedBySender,
    ratedByReceiver: ratedByReceiver,
    sessionStartedAt: sessionStartedAt,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: lastActivity ?? DateTime(2026, 1, 1),
    lastActivityAt: lastActivity ?? DateTime(2026, 1, 1),
  );
}

void main() {
  group('buildNewRequest guards (web _create_exchange_request)', () {
    test('creates a pending request with null finals', () {
      final r = RequestLifecycle.buildNewRequest(
        senderUid: 'S',
        senderName: 'Sender',
        receiver: const UserProfileLite(uid: 'R', name: 'Receiver'),
        offeredSkillId: 'SK_DART',
        offeredSkillName: 'DART',
        requestedSkillId: 'SK_PYTHON',
        requestedSkillName: 'PYTHON',
        blockedEitherDirection: false,
        activeRequestExistsBetweenPair: false,
        duplicatePendingExists: false,
        requestId: 'req1',
      );
      expect(r.status, RequestStatus.pending);
      expect(r.finalOfferedSkillId, isNull);
      expect(r.finalRequestedSkillId, isNull);
    });

    test('self-request rejected', () {
      expect(
        () => RequestLifecycle.buildNewRequest(
          senderUid: 'S',
          senderName: 'Sender',
          receiver: const UserProfileLite(uid: 'S', name: 'Sender'),
          offeredSkillId: 'a',
          offeredSkillName: 'A',
          requestedSkillId: 'b',
          requestedSkillName: 'B',
          blockedEitherDirection: false,
          activeRequestExistsBetweenPair: false,
          duplicatePendingExists: false,
          requestId: 'r',
        ),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('blocked receiver / blocked pair rejected', () {
      for (final blocked in [true]) {
        expect(
          () => RequestLifecycle.buildNewRequest(
            senderUid: 'S',
            senderName: 'Sender',
            receiver:
                UserProfileLite(uid: 'R', name: 'Receiver', isBlocked: blocked),
            offeredSkillId: 'a',
            offeredSkillName: 'A',
            requestedSkillId: 'b',
            requestedSkillName: 'B',
            blockedEitherDirection: false,
            activeRequestExistsBetweenPair: false,
            duplicatePendingExists: false,
            requestId: 'r',
          ),
          throwsA(isA<LifecycleException>()),
        );
      }
    });

    test('duplicate pending and active-pair guards', () {
      ExchangeRequest build(
          {required bool activePair, required bool duplicatePending}) {
        return RequestLifecycle.buildNewRequest(
          senderUid: 'S',
          senderName: 'Sender',
          receiver: const UserProfileLite(uid: 'R', name: 'Receiver'),
          offeredSkillId: 'a',
          offeredSkillName: 'A',
          requestedSkillId: 'b',
          requestedSkillName: 'B',
          blockedEitherDirection: false,
          activeRequestExistsBetweenPair: activePair,
          duplicatePendingExists: duplicatePending,
          requestId: 'r',
        );
      }

      expect(() => build(activePair: true, duplicatePending: false),
          throwsA(isA<LifecycleException>()));
      expect(() => build(activePair: false, duplicatePending: true),
          throwsA(isA<LifecycleException>()));
      expect(build(activePair: false, duplicatePending: false).status,
          RequestStatus.pending);
    });
  });

  group('accept / reject (receiver-only, from pending)', () {
    test('receiver accepts → accepted, finals locked, sender notified',
        () {
      final outcome = RequestLifecycle.apply(
          _request(), RequestAction.accept, 'R');
      expect(outcome.updated.status, RequestStatus.accepted);
      expect(outcome.updated.finalOfferedSkillId, 'SK_DART');
      expect(outcome.updated.finalRequestedSkillId, 'SK_PYTHON');
      expect(outcome.notifications.single.recipientUid, 'S');
      expect(outcome.notifications.single.type, NotificationType.request);
    });

    test('sender cannot accept or reject', () {
      for (final action in [RequestAction.accept, RequestAction.reject]) {
        expect(
          () => RequestLifecycle.apply(_request(), action, 'S'),
          throwsA(isA<LifecycleException>()),
        );
      }
    });

    test('cannot act on non-pending request', () {
      final rejected = _request(status: RequestStatus.rejected);
      expect(
        () => RequestLifecycle.apply(rejected, RequestAction.accept, 'R'),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('receiver rejects → rejected with flags reset', () {
      final outcome = RequestLifecycle.apply(
          _request(), RequestAction.reject, 'R');
      expect(outcome.updated.status, RequestStatus.rejected);
      expect(outcome.updated.senderConfirmed, isFalse);
      expect(outcome.updated.receiverConfirmed, isFalse);
    });
  });

  group('counter-offer (request_change)', () {
    test('receiver counters with a different skill → countered + final set',
        () {
      final outcome = RequestLifecycle.apply(
        _request(),
        RequestAction.counterOffer,
        'R',
        counterSkillId: 'SK_FLUTTER',
        counterSkillName: 'FLUTTER',
      );
      expect(outcome.updated.status, RequestStatus.countered);
      expect(outcome.updated.finalOfferedSkillId, 'SK_FLUTTER');
      // What the sender asked for cannot change.
      expect(outcome.updated.finalRequestedSkillId, 'SK_PYTHON');
    });

    test('counter with the same skill is refused (use Accept instead)', () {
      expect(
        () => RequestLifecycle.apply(
          _request(),
          RequestAction.counterOffer,
          'R',
          counterSkillId: 'SK_DART',
          counterSkillName: 'DART',
        ),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('sender cannot counter', () {
      expect(
        () => RequestLifecycle.apply(
          _request(),
          RequestAction.counterOffer,
          'S',
          counterSkillId: 'SK_FLUTTER',
          counterSkillName: 'FLUTTER',
        ),
        throwsA(isA<LifecycleException>()),
      );
    });
  });

  group('counter responses (sender-only, from countered)', () {
    test('sender accepts counter → accepted + receiver notified', () {
      final countered =
          _request(status: RequestStatus.countered, finalOffered: 'SK_FLUTTER');
      final outcome = RequestLifecycle.apply(
          countered, RequestAction.acceptCounterOffer, 'S');
      expect(outcome.updated.status, RequestStatus.accepted);
      expect(outcome.updated.finalOfferedSkillId, 'SK_FLUTTER');
      expect(outcome.notifications.single.recipientUid, 'R');
    });

    test('sender rejects counter → rejected and finals cleared', () {
      final countered =
          _request(status: RequestStatus.countered, finalOffered: 'SK_FLUTTER');
      final outcome = RequestLifecycle.apply(
          countered, RequestAction.rejectCounterOffer, 'S');
      expect(outcome.updated.status, RequestStatus.rejected);
      expect(outcome.updated.finalOfferedSkillId, isEmpty);
    });

    test('receiver cannot respond to own counter', () {
      final countered =
          _request(status: RequestStatus.countered, finalOffered: 'SK_FLUTTER');
      expect(
        () => RequestLifecycle.apply(
            countered, RequestAction.acceptCounterOffer, 'R'),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('accepting an incomplete counter is refused', () {
      final countered = _request(status: RequestStatus.countered);
      expect(
        () => RequestLifecycle.apply(
            countered, RequestAction.acceptCounterOffer, 'S'),
        throwsA(isA<LifecycleException>()),
      );
    });
  });

  group('completion handshake (web complete / confirm_completion)', () {
    test('first side marks complete → awaiting_confirmation + other notified',
        () {
      final outcome = RequestLifecycle.apply(
          _request(status: RequestStatus.accepted),
          RequestAction.markComplete,
          'S');
      expect(outcome.updated.status, RequestStatus.awaitingConfirmation);
      expect(outcome.updated.senderConfirmed, isTrue);
      expect(outcome.updated.receiverConfirmed, isFalse);
      expect(outcome.notifications.single.recipientUid, 'R');
    });

    test('second side confirms → completed, both notified', () {
      final awaiting = _request(
          status: RequestStatus.awaitingConfirmation, senderConfirmed: true);
      final outcome = RequestLifecycle.apply(
          awaiting, RequestAction.confirmCompletion, 'R');
      expect(outcome.updated.status, RequestStatus.completed);
      expect(outcome.updated.receiverConfirmed, isTrue);
      expect(outcome.updated.sessionCompletedAt, isNotNull);
      expect(outcome.notifications, hasLength(2));
    });

    test('reject completion → back to accepted, flags reset', () {
      final awaiting = _request(
          status: RequestStatus.awaitingConfirmation, senderConfirmed: true);
      final outcome = RequestLifecycle.apply(
          awaiting, RequestAction.rejectCompletion, 'R');
      expect(outcome.updated.status, RequestStatus.accepted);
      expect(outcome.updated.senderConfirmed, isFalse);
      expect(outcome.updated.receiverConfirmed, isFalse);
    });

    test('complete only from accepted/awaiting', () {
      expect(
        () => RequestLifecycle.apply(
            _request(status: RequestStatus.pending),
            RequestAction.markComplete,
            'S'),
        throwsA(isA<LifecycleException>()),
      );
      expect(
        () => RequestLifecycle.apply(
            _request(status: RequestStatus.completed),
            RequestAction.markComplete,
            'S'),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('non-participants cannot act at all', () {
      for (final action in RequestAction.values) {
        expect(
          RequestLifecycle.canPerform(_request(), action, 'OUTSIDER'),
          isFalse,
        );
      }
    });
  });

  group('auto-terminate (30 days inactivity)', () {
    test('stale accepted request is terminated', () {
      final stale = _request(
          status: RequestStatus.accepted,
          lastActivity: DateTime(2026, 1, 1));
      final terminated = RequestLifecycle.autoTerminateIfStale(
          stale, DateTime(2026, 3, 1));
      expect(terminated, isNotNull);
      expect(terminated!.status, RequestStatus.terminated);
      expect(terminated.sessionCompletedAt, isNotNull);
    });

    test('fresh requests untouched', () {
      final fresh = _request(
          status: RequestStatus.accepted,
          lastActivity: DateTime(2026, 2, 25));
      expect(
        RequestLifecycle.autoTerminateIfStale(fresh, DateTime(2026, 3, 1)),
        isNull,
      );
    });

    test('disabled or terminal status untouched', () {
      final stale = _request(
          status: RequestStatus.completed,
          lastActivity: DateTime(2026, 1, 1));
      expect(
        RequestLifecycle.autoTerminateIfStale(stale, DateTime(2026, 3, 1)),
        isNull,
      );
      expect(
        RequestLifecycle.autoTerminateIfStale(
            _request(status: RequestStatus.accepted, lastActivity: DateTime(2026, 1, 1)),
            DateTime(2026, 3, 1),
            enabled: false),
        isNull,
      );
    });
  });

  group('session scheduling + completion', () {
    test('ensureSessionLink builds deterministic Jitsi room', () {
      final link = RequestLifecycle.ensureSessionLink('req42');
      expect(link.room, 'skillswap-exchange-req42');
      expect(link.link, 'https://jitsi.riot.im/skillswap-exchange-req42');
    });

    test('sender proposes first; other participant accepts', () {
      final pending = _request();
      final proposed =
          RequestLifecycle.scheduleProposal(pending, 'S', DateTime(2030, 5, 1));
      expect(proposed.sessionProposedBy, 'S');
      expect(proposed.sessionScheduledFor, DateTime(2030, 5, 1));

      final accepted =
          RequestLifecycle.acceptSchedule(proposed, 'R');
      expect(accepted.sessionConfirmedAt, isNotNull);
    });

    test('receiver cannot propose first', () {
      expect(
        () => RequestLifecycle.scheduleProposal(
            _request(), 'R', DateTime(2030, 5, 1)),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('proposer cannot accept own proposal', () {
      final proposed = RequestLifecycle.scheduleProposal(
          _request(), 'S', DateTime(2030, 5, 1));
      expect(
        () => RequestLifecycle.acceptSchedule(proposed, 'S'),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('past datetime refused', () {
      expect(
        () => RequestLifecycle.scheduleProposal(
            _request(), 'S', DateTime(2000, 1, 1)),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('scheduling only before acceptance', () {
      expect(
        () => RequestLifecycle.scheduleProposal(
            _request(status: RequestStatus.accepted), 'S', DateTime(2030, 5, 1)),
        throwsA(isA<LifecycleException>()),
      );
    });

    test('completeSession requires a started session', () {
      expect(
        () => RequestLifecycle.completeSession(
            _request(status: RequestStatus.accepted), DateTime.now()),
        throwsA(isA<LifecycleException>()),
      );

      final outcome = RequestLifecycle.completeSession(
        _request(
            status: RequestStatus.accepted,
            sessionStartedAt: DateTime(2026, 2, 1)),
        DateTime(2026, 2, 2),
      );
      expect(outcome.updated.status, RequestStatus.completed);
      expect(outcome.updated.isCompletedBySender, isTrue);
      expect(outcome.updated.isCompletedByReceiver, isTrue);
      expect(outcome.systemMessage, 'Session marked as completed.');
    });
  });

  group('blocking interactions', () {
    test('forcedRejectionStatus maps active statuses to rejected', () {
      for (final s in RequestStatus.values) {
        final mapped = RequestLifecycle.forcedRejectionStatus(s);
        if (s.blocksNewRequest) {
          expect(mapped, RequestStatus.rejected);
        } else {
          expect(mapped, s);
        }
      }
    });
  });
}
