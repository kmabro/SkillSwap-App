import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/models/app_notification.dart';
import 'package:skillswap_mobile/domain/models/chat_message.dart';
import 'package:skillswap_mobile/domain/models/exchange_request.dart';
import 'package:skillswap_mobile/domain/models/report.dart';
import 'package:skillswap_mobile/domain/models/skill.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';

void main() {
  group('UserProfile round-trip + derived values', () {
    final profile = UserProfile(
      uid: 'u1',
      name: 'Ada Lovelace',
      username: 'ada',
      email: 'ada@example.com',
      availabilityStatus: AvailabilityStatus.busy,
      availability: false,
      ratingSum: 47,
      ratingCount: 10,
      offeredCount: 3,
      wantedCount: 2,
      createdAt: DateTime(2026, 1, 15, 10),
      lastSeenAt: DateTime(2026, 10, 1, 9),
    );

    test('Firestore map round-trip preserves fields', () {
      final restored =
          UserProfile.fromFirestore('u1', profile.toFirestore());
      expect(restored.name, profile.name);
      expect(restored.availabilityStatus, AvailabilityStatus.busy);
      expect(restored.ratingSum, 47);
      expect(restored.offeredCount, 3);
      expect(restored.createdAt, profile.createdAt);
      expect(restored.lastSeenAt, profile.lastSeenAt);
    });

    test('averageRating is mean with 2 decimals, null when unrated', () {
      expect(profile.averageRating, 4.7);
      expect(const UserProfile(
              uid: 'x',
              name: 'n',
              username: 'u',
              email: 'e@e.e')
          .averageRating,
          isNull);
    });
  });

  group('Skill + UserSkill round-trip', () {
    test('Skill round-trip', () {
      final skill = Skill(
        id: 'abc',
        nameUpper: 'PYTHON',
        nameDisplay: 'Python',
        category: 'Coding',
        status: 'blocked',
        createdAt: DateTime(2026, 2, 2),
      );
      final restored = Skill.fromFirestore('abc', skill.toFirestore());
      expect(restored.nameUpper, 'PYTHON');
      expect(restored.status, 'blocked');
      expect(restored.isActive, isFalse);
      expect(restored.createdAt, skill.createdAt);
    });

    test('UserSkill deterministic document id and round-trip', () {
      const us = UserSkill(
        uid: 'u1',
        skillId: 's1',
        skillNameUpper: 'DART',
        kind: SkillKind.wanted,
        level: SkillLevel.expert,
        category: 'Coding',
      );
      expect(us.documentId, 'u1_s1_wanted');
      final restored = UserSkill.fromFirestore(us.documentId, us.toFirestore());
      expect(restored.kind, SkillKind.wanted);
      expect(restored.level, SkillLevel.expert);
      expect(restored.skillNameUpper, 'DART');
    });
  });

  group('ExchangeRequest round-trip + epoch-cleared dates', () {
    final request = ExchangeRequest(
      id: 'r1',
      senderUid: 'a',
      receiverUid: 'b',
      senderName: 'A',
      receiverName: 'B',
      offeredSkillId: 'o',
      offeredSkillName: 'OFFER',
      requestedSkillId: 'p',
      requestedSkillName: 'ASK',
      status: RequestStatus.awaitingConfirmation,
      sessionScheduledFor: DateTime(2026, 5, 1, 15),
      senderLastPingAt: DateTime(2026, 5, 1, 14),
      receiverLastPingAt: DateTime.fromMillisecondsSinceEpoch(0), // cleared
      createdAt: DateTime(2026, 4, 1),
      updatedAt: DateTime(2026, 4, 2),
    );

    test('round-trip preserves fields; cleared ping reads back as null', () {
      final restored =
          ExchangeRequest.fromFirestore('r1', request.toFirestore());
      expect(restored.status, RequestStatus.awaitingConfirmation);
      expect(restored.sessionScheduledFor, request.sessionScheduledFor);
      expect(restored.senderLastPingAt, request.senderLastPingAt);
      expect(restored.receiverLastPingAt, isNull,
          reason: 'epoch sentinel must deserialize to null');
      expect(restored.effectiveOfferedSkillName, 'OFFER');
    });

    test('effectiveLastActivity follows ping → started → confirmed → updated',
        () {
      final r = request.copyWith(sessionStartedAt: DateTime(2026, 5, 1, 16));
      expect(r.effectiveLastActivity, request.senderLastPingAt);
    });
  });

  group('ChatMessage + Conversation', () {
    test('message round-trip with system type', () {
      final m = ChatMessage(
        id: 'm1',
        senderUid: 'a',
        receiverUid: 'b',
        text: '[SYSTEM] Session is now active.',
        type: MessageType.system,
        createdAt: DateTime(2026, 5, 1, 12),
      );
      final restored = ChatMessage.fromFirestore('m1', m.toFirestore());
      expect(restored.isSystem, isTrue);
      expect(restored.isMine('a'), isFalse,
          reason: 'system messages are never "mine"');
      expect(restored.isMine('b'), isFalse);
      expect(ChatMessage.fromFirestore('m1',
              const ChatMessage(id: 'mx', senderUid: 'a', receiverUid: 'b', text: 'hi')
                  .toFirestore())
          .isMine('a'), isTrue);
    });

    test('conversation id is order-independent (sorted pair)', () {
      expect(Conversation.conversationIdFor('b_uid', 'a_uid'),
          Conversation.conversationIdFor('a_uid', 'b_uid'));
      expect(
          Conversation.conversationIdFor('a_uid', 'b_uid'), 'a_uid_b_uid');
    });

    test('unreadFor maps to the right participant', () {
      const c = Conversation(
        id: 'a_b',
        participantUids: ['a', 'b'],
        unreadByA: 2,
        unreadByB: 5,
        markedUnreadBy: ['a'],
      );
      expect(c.unreadFor('a'), 2);
      expect(c.unreadFor('b'), 5);
      expect(c.isMarkedUnreadFor('a'), isTrue);
      expect(c.isMarkedUnreadFor('b'), isFalse);
      expect(c.otherUid('a'), 'b');
    });
  });

  group('AppNotification + Review', () {
    test('notification round-trip', () {
      final n = AppNotification(
        id: 'n1',
        uid: 'u1',
        message: 'You have a new request',
        type: NotificationType.request,
        route: '/requests',
        createdAt: DateTime(2026, 6, 1),
      );
      final restored = AppNotification.fromFirestore('n1', n.toFirestore());
      expect(restored.type, NotificationType.request);
      expect(restored.isRead, isFalse);
    });

    test('review document id enforces one review per rater per exchange', () {
      final r = Review(
        exchangeRequestId: 'req9',
        fromUid: 'user1',
        toUid: 'user2',
        rating: 5,
        feedback: 'Excellent teacher',
        createdAt: DateTime(2026, 6, 1),
      );
      expect(r.documentId, 'req9_user1');
      final restored = Review.fromFirestore(r.documentId, r.toFirestore());
      expect(restored.rating, 5);
      expect(restored.feedback, 'Excellent teacher');
    });
  });

  group('UserReport + BlockedUser', () {
    test('report round-trip keeps the admin state machine status', () {
      final report = UserReport(
        id: 'rep1',
        reporterUid: 'a',
        targetUid: 'b',
        reason: ReportReason.spam,
        status: ReportStatus.reviewing,
        description: 'spammy messages',
        attachments: const ['https://storage/x.png'],
        createdAt: DateTime(2026, 6, 1),
      );
      final restored = UserReport.fromFirestore('rep1', report.toFirestore());
      expect(restored.reason, ReportReason.spam);
      expect(restored.status, ReportStatus.reviewing);
      expect(restored.isActive, isTrue);
      expect(restored.attachments, hasLength(1));
    });

    test('report status transitions match the web state machine', () {
      expect(ReportStatus.pending.allowedTransitions(),
          {ReportStatus.reviewing, ReportStatus.blocked});
      expect(ReportStatus.reviewing.allowedTransitions(),
          {ReportStatus.resolved, ReportStatus.warned, ReportStatus.blocked});
      expect(ReportStatus.warned.allowedTransitions(), isEmpty);
      expect(ReportStatus.resolved.allowedTransitions(), isEmpty);
      expect(ReportStatus.blocked.allowedTransitions(),
          {ReportStatus.reviewing});
    });

    test('blocked-user document id is directional', () {
      expect(BlockedUser.documentIdFor('x', 'y'), 'x_y');
      expect(BlockedUser.documentIdFor('y', 'x'), 'y_x');
      final b = BlockedUser(
          blockerUid: 'x', blockedUid: 'y', createdAt: DateTime(2026, 1, 1));
      final restored = BlockedUser.fromFirestore('x_y', b.toFirestore());
      expect(restored.blockerUid, 'x');
      expect(restored.blockedUid, 'y');
    });
  });
}
