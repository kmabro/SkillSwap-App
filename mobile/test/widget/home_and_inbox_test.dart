import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';
import 'package:skillswap_mobile/features/chat/screens/inbox_screen.dart';
import 'package:skillswap_mobile/features/chat/screens/chat_thread_screen.dart';
import 'package:skillswap_mobile/services/repository_providers.dart';
import 'package:skillswap_mobile/services/repositories/auth_repository.dart';
import 'package:skillswap_mobile/services/repositories/settings_repository.dart';
import '../fakes/fake_repositories.dart';

void main() {
  const meUser = UserProfile(
    uid: 'me',
    email: 'me@example.com',
    name: 'My Name',
    username: 'myname',
  );

  const otherUser = UserProfile(
    uid: 'other',
    email: 'other@example.com',
    name: 'Other User',
    username: 'otheruser',
  );

  testWidgets('InboxScreen pumps and renders properly with empty conversations', (tester) async {
    final chat = FakeChatRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatRepositoryProvider.overrideWithValue(chat),
          currentUidProvider.overrideWithValue('me'),
          meProvider.overrideWith((ref) => Stream.value(meUser)),
          userProfileProvider.overrideWith((ref, uid) => Stream.value(uid == 'me' ? meUser : otherUser)),
          authStateProvider.overrideWith((ref) => Stream.value(
              const AppAuthUser(uid: 'me', email: 'me@example.com', emailVerified: true))),
          conversationsProvider.overrideWith((ref) => Stream.value(const [])),
          activeRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          incomingRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          outgoingRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          completedRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          settingsProvider.overrideWith((ref) => Stream.value(PlatformSettings.defaults)),
        ],
        child: const MaterialApp(home: InboxScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Conversations'), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
  });

  testWidgets('ChatThreadScreen pumps and renders without throwing', (tester) async {
    final chat = FakeChatRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          chatRepositoryProvider.overrideWithValue(chat),
          currentUidProvider.overrideWithValue('me'),
          meProvider.overrideWith((ref) => Stream.value(meUser)),
          userProfileProvider.overrideWith((ref, uid) => Stream.value(otherUser)),
          authStateProvider.overrideWith((ref) => Stream.value(
              const AppAuthUser(uid: 'me', email: 'me@example.com', emailVerified: true))),
          messagesProvider.overrideWith((ref, _) => Stream.value(const [])),
          threadConversationProvider.overrideWith((ref, _) => Stream.value(null)),
          activeRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          completedRequestsProvider.overrideWith((ref) => Stream.value(const [])),
          settingsProvider.overrideWith((ref) => Stream.value(PlatformSettings.defaults)),
        ],
        child: const MaterialApp(
          home: ChatThreadScreen(otherUid: 'other'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });
}
