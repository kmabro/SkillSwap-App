import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/core/errors/failures.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/models/chat_message.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';
import 'package:skillswap_mobile/features/chat/screens/chat_thread_screen.dart';
import 'package:skillswap_mobile/features/chat/screens/inbox_screen.dart'
    show userProfileProvider;
import 'package:skillswap_mobile/services/repository_providers.dart';
import 'package:skillswap_mobile/services/repositories/auth_repository.dart';
import 'package:skillswap_mobile/services/repositories/settings_repository.dart';

import '../fakes/fake_repositories.dart';

void main() {
  late FakeChatRepository chat;

  ChatMessage message({
    required String id,
    required String from,
    required String to,
    String text = 'Hi',
    MessageType type = MessageType.user,
    DateTime? createdAt,
    Map<String, List<String>> reactions = const {},
    DateTime? deletedAt,
  }) =>
      ChatMessage(
        id: id,
        senderUid: from,
        receiverUid: to,
        text: text,
        type: type,
        createdAt: createdAt,
        reactions: reactions,
        deletedAt: deletedAt,
      );

  setUp(() {
    chat = FakeChatRepository(initial: [
      ChatMessage(
        id: 'm1',
        senderUid: 'other',
        receiverUid: 'me',
        text: 'Hello there!',
        createdAt: DateTime(2026, 10, 24, 10),
      ),
      ChatMessage(
        id: 'm2',
        senderUid: 'me',
        receiverUid: 'other',
        text: '[SYSTEM] Session is now active. Join here: https://meet.jit.si/x',
        type: MessageType.system,
        createdAt: DateTime(2026, 10, 24, 10, 1),
      ),
      ChatMessage(
        id: 'm3',
        senderUid: 'me',
        receiverUid: 'other',
        text: 'Sounds great, see you soon.',
        createdAt: DateTime(2026, 10, 24, 10, 2),
      ),
    ]);
  });

  Future<void> pumpThread(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatRepositoryProvider.overrideWithValue(chat),
          authStateProvider.overrideWith((ref) => Stream.value(
              const AppAuthUser(
                  uid: 'me', email: 'me@example.com', emailVerified: true))),
          userProfileProvider.overrideWith((ref, uid) => Stream.value(UserProfile(
                uid: 'other',
                name: 'Other User',
                username: 'other',
                email: 'other@example.com',
                lastSeenAt: DateTime.now(),
              ))),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ],
        child: const MaterialApp(home: ChatThreadScreen(otherUid: 'other')),
      ),
    );
    await tester.pump(); // let streams deliver
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('renders both user messages and strips the SYSTEM prefix',
      (tester) async {
    await pumpThread(tester);

    expect(find.text('Hello there!'), findsOneWidget);
    expect(find.text('Sounds great, see you soon.'), findsOneWidget);
    // System bubble shows friendly text without the raw prefix.
    expect(find.textContaining('Session is now active'), findsOneWidget);
    expect(find.textContaining('[SYSTEM]'), findsNothing);
    // App bar shows the peer's name and presence.
    expect(find.text('Other User'), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
  });

  testWidgets('sending a message appends it to the thread', (tester) async {
    await pumpThread(tester);

    await tester.enterText(find.byType(TextField).first, 'Ping!');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump(); // send begins
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Ping!'), findsOneWidget);
    expect(chat.sentLog, hasLength(1));
    expect(chat.sentLog.single['from'], 'me');
    expect(chat.sentLog.single['to'], 'other');
    expect(chat.readCalls, greaterThan(0),
        reason: 'opening the thread marks it read');
  });

  testWidgets('read receipts render the timestamp on bubbles',
      (tester) async {
    await pumpThread(tester);
    // User bubbles carry a HH:mm label (the system bubble does not).
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('10:02'), findsOneWidget);
    expect(find.text('10:01'), findsNothing);
  });

  // ------------------------------------------------------ typing indicator

  testWidgets("header shows 'typing…' while the peer heartbeat is fresh",
      (tester) async {
    chat = FakeChatRepository(
      initial: const [],
      conversation: Conversation(
        id: 'me_other',
        participantUids: ['me', 'other'],
        typingB: DateTime.now(), // other = participants[1] is typing
      ),
    );
    await pumpThread(tester);

    expect(find.text('typing…'), findsOneWidget);
    expect(find.text('Active now'), findsNothing);
  });

  testWidgets('a stale heartbeat keeps showing the presence label',
      (tester) async {
    chat = FakeChatRepository(
      initial: const [],
      conversation: Conversation(
        id: 'me_other',
        participantUids: ['me', 'other'],
        typingB: DateTime.now().subtract(const Duration(seconds: 30)),
      ),
    );
    await pumpThread(tester);

    expect(find.text('typing…'), findsNothing);
    expect(find.text('Active now'), findsOneWidget);
  });

  testWidgets('setTyping on the fake flips the peer slot and the header',
      (tester) async {
    chat = FakeChatRepository(
      initial: const [],
      conversation: const Conversation(
          id: 'me_other', participantUids: ['me', 'other']),
    );
    await pumpThread(tester);
    expect(find.text('Active now'), findsOneWidget);

    await chat.setTyping('me_other', 'other'); // other → typingB slot
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('typing…'), findsOneWidget);
    expect(chat.conversation?.typingB, isNotNull);
    expect(chat.conversation?.typingA, isNull);
  });

  testWidgets('typing heartbeats are throttled to once per 3 seconds',
      (tester) async {
    await pumpThread(tester);

    await tester.enterText(find.byType(TextField).first, 'H');
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'He');
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Hel');
    await tester.pump();

    expect(chat.typingLog, hasLength(1));
    expect(chat.typingLog.single['uid'], 'me');
    expect(chat.typingLog.single['conversationId'], 'me_other');
  });

  // ----------------------------------------------------------- reactions

  testWidgets('reaction chips render under the bubble with counts',
      (tester) async {
    chat = FakeChatRepository(initial: [
      message(
          id: 'm1',
          from: 'other',
          to: 'me',
          text: 'Hello!',
          createdAt: DateTime(2026, 10, 24, 10),
          reactions: {
            '👍': ['me', 'other'],
            '❤️': ['other'],
          }),
    ]);
    await pumpThread(tester);

    expect(find.text('👍'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: 'count shown when > 1');
  });

  testWidgets('long-press sheet toggles reactions on both bubbles',
      (tester) async {
    // Emoji buttons live in the sheet; chips (same glyph) live under the
    // bubbles — scope taps to the sheet so both can coexist.
    Finder sheetEmoji(String emoji) => find.descendant(
        of: find.byType(BottomSheet), matching: find.text(emoji));

    await pumpThread(tester);

    // Peer's message: reactions offered, unsend is not.
    await tester.longPress(find.text('Hello there!'));
    await tester.pumpAndSettle();
    expect(find.text('Unsend'), findsNothing);
    await tester.tap(sheetEmoji('👍'));
    await tester.pumpAndSettle(); // sheet pops (exit animation)
    expect(find.text('👍'), findsOneWidget); // chip under the peer bubble

    // My message: reaction lands, and tapping the same emoji removes it.
    await tester.longPress(find.text('Sounds great, see you soon.'));
    await tester.pumpAndSettle();
    expect(find.text('Unsend'), findsOneWidget);
    expect(find.text('Remove reaction (👍)'), findsNothing,
        reason: 'no reaction of mine on my own message yet');
    await tester.tap(sheetEmoji('😮'));
    await tester.pumpAndSettle();
    expect(find.text('😮'), findsOneWidget);

    await tester.longPress(find.text('Sounds great, see you soon.'));
    await tester.pumpAndSettle();
    expect(find.text('Remove reaction (😮)'), findsOneWidget);
    await tester.tap(sheetEmoji('😮')); // toggles my 😮 off
    await tester.pumpAndSettle();
    expect(find.text('😮'), findsNothing);
  });

  // -------------------------------------------------------------- unsend

  testWidgets('unsending my message replaces content with a placeholder',
      (tester) async {
    await pumpThread(tester);

    await tester.longPress(find.text('Sounds great, see you soon.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unsend'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Message unsent'), findsOneWidget);
    expect(find.text('Sounds great, see you soon.'), findsNothing);
    expect(find.text('10:02'), findsNothing,
        reason: 'unsent bubbles drop the timestamp emphasis');
  });

  testWidgets('unsending hides attachments behind the placeholder',
      (tester) async {
    chat = FakeChatRepository(initial: [
      ChatMessage(
        id: 'm1',
        senderUid: 'me',
        receiverUid: 'other',
        text: 'See this',
        attachmentUrl: 'https://example.com/doc.pdf',
        attachmentType: 'file',
        createdAt: DateTime(2026, 10, 24, 10),
      ),
    ]);
    await pumpThread(tester);
    expect(find.text('Open attachment (file)'), findsOneWidget);

    await tester.longPress(find.text('See this'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unsend'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Message unsent'), findsOneWidget);
    expect(find.text('See this'), findsNothing);
    expect(find.text('Open attachment (file)'), findsNothing);
  });

  testWidgets('system messages offer no long-press actions', (tester) async {
    await pumpThread(tester);

    await tester.longPress(find.textContaining('Session is now active'));
    await tester.pumpAndSettle();

    expect(find.text('Unsend'), findsNothing);
    expect(find.text('👍'), findsNothing, reason: 'no reaction sheet opens');
  });

  test('unsendMessage rejects non-senders and system messages', () async {
    await chat.unsendMessage('me_other', 'm3', 'me'); // sender → allowed

    expect(
        () => chat.unsendMessage('me_other', 'm1', 'me'),
        throwsA(isA<PermissionFailure>()), // peer's message
        reason: 'only the sender may unsend');
    expect(
        () => chat.unsendMessage('me_other', 'm2', 'me'),
        throwsA(isA<PermissionFailure>()), // system message
        reason: 'system messages cannot be unsent');
  });

  // ------------------------------------------------ model-level behaviour

  group('Conversation typing slots', () {
    test('typingAtFor maps sorted participants to deterministic slots', () {
      final conv = Conversation(
        id: 'a_b',
        participantUids: ['a', 'b'],
        typingA: DateTime(2026, 10, 24, 9),
        typingB: DateTime(2026, 10, 24, 10),
      );
      expect(conv.typingAtFor('a'), DateTime(2026, 10, 24, 9));
      expect(conv.typingAtFor('b'), DateTime(2026, 10, 24, 10));
      expect(conv.typingAtFor('c'), isNull, reason: 'not a participant');
    });

    test('isOtherTyping is true only inside the 8 s window', () {
      final fresh = Conversation(
        id: 'a_b',
        participantUids: ['a', 'b'],
        typingB: DateTime.now(),
      );
      expect(fresh.isOtherTyping('a'), isTrue);
      expect(fresh.isOtherTyping('b'), isFalse, reason: 'a is not typing');

      final stale = Conversation(
        id: 'a_b',
        participantUids: ['a', 'b'],
        typingB: DateTime.now().subtract(const Duration(seconds: 9)),
      );
      expect(stale.isOtherTyping('a'), isFalse);
    });

    test('typing heartbeats round-trip through firestore maps', () {
      final at = DateTime.now();
      final conv = Conversation(
          id: 'a_b', participantUids: ['a', 'b'], typingA: at);
      final restored = Conversation.fromFirestore('a_b', conv.toFirestore());
      expect(restored.typingAtFor('a')?.toIso8601String(),
          at.toIso8601String());
      expect(restored.typingB, isNull);
    });
  });

  group('ChatMessage reactions', () {
    ChatMessage withReactions(Map<String, List<String>> reactions) =>
        message(id: 'm', from: 'a', to: 'b', reactions: reactions);

    test('reactionsAfterToggle adds, switches and removes (one per user)',
        () {
      final added = withReactions(const {}).reactionsAfterToggle('u1', '👍');
      expect(added, {
        '👍': ['u1']
      });

      final two = withReactions(added).reactionsAfterToggle('u2', '👍');
      expect(two, {
        '👍': ['u1', 'u2']
      });

      // Switching emoji moves the uid instead of duplicating it.
      final switched = withReactions(two).reactionsAfterToggle('u1', '❤️');
      expect(switched, {
        '👍': ['u2'],
        '❤️': ['u1'],
      });

      // Tapping my own emoji removes it.
      final removed = withReactions(switched).reactionsAfterToggle('u1', '❤️');
      expect(removed, {
        '👍': ['u2'],
      });

      // Dropping the last reaction leaves no empty lists behind.
      final empty = withReactions(removed).reactionsAfterToggle('u2', '👍');
      expect(empty, isEmpty);
    });

    test('reactions and deletedAt round-trip through firestore maps', () {
      final m = message(
        id: 'm',
        from: 'a',
        to: 'b',
        reactions: {
          '👍': ['u1'],
        },
        deletedAt: DateTime.now(),
      );
      final restored = ChatMessage.fromFirestore('m', m.toFirestore());
      expect(restored.reactions, {
        '👍': ['u1'],
      });
      expect(restored.isDeleted, isTrue);
      expect(restored.toFirestore().containsKey('deletedAt'), isTrue);

      // Missing fields collapse safely; epoch-sentinel dates read as null.
      final bare = ChatMessage.fromFirestore('m2',
          {'senderUid': 'a', 'receiverUid': 'b', 'text': ''});
      expect(bare.reactions, isEmpty);
      expect(bare.deletedAt, isNull);

      final sentinel = ChatMessage.fromFirestore('m3',
          {'senderUid': 'a', 'receiverUid': 'b', 'text': '', 'deletedAt': 0});
      expect(sentinel.isDeleted, isFalse);
      expect(
          ChatMessage.fromFirestore('m3',
                  {'senderUid': 'a', 'receiverUid': 'b', 'reactions': 'junk'})
              .reactions,
          isEmpty,
          reason: 'malformed reactions collapse to an empty map');
    });
  });

  tearDown(() => chat.dispose());
}
