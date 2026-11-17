import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/models/app_notification.dart';
import 'package:skillswap_mobile/features/notifications/screens/notifications_screen.dart';
import 'package:skillswap_mobile/services/repository_providers.dart';

import '../fakes/fake_repositories.dart';

void main() {
  Widget buildScreen({
    required FakeNotificationsRepository repo,
    String? currentUid = 'user_1',
  }) {
    return ProviderScope(
      overrides: [
        notificationsRepositoryProvider.overrideWithValue(repo),
        notificationsProvider.overrideWith((ref) => repo.watchNotifications('user_1')),
        currentUidProvider.overrideWithValue(currentUid),
      ],
      child: const MaterialApp(
        home: NotificationsScreen(),
      ),
    );
  }

  testWidgets('renders empty state when there are no notifications',
      (tester) async {
    final repo = FakeNotificationsRepository(initial: []);

    await tester.pumpWidget(buildScreen(repo: repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('No notifications yet'), findsOneWidget);
    expect(find.text('All (0)'), findsOneWidget);
    expect(find.text('Unread (0)'), findsOneWidget);
  });

  testWidgets('filters unread notifications and marks all read via menu',
      (tester) async {
    final n1 = AppNotification(
      id: 'n1',
      uid: 'user_1',
      message: 'Alex sent you a swap offer.',
      type: NotificationType.request,
      createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      isRead: false,
    );
    final n2 = AppNotification(
      id: 'n2',
      uid: 'user_1',
      message: 'Maria rated your session 5 stars.',
      type: NotificationType.rating,
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      isRead: true,
    );

    final repo = FakeNotificationsRepository(initial: [n1, n2]);

    await tester.pumpWidget(buildScreen(repo: repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Both should be visible in 'All'
    expect(find.text('Alex sent you a swap offer.'), findsOneWidget);
    expect(find.text('Maria rated your session 5 stars.'), findsOneWidget);

    // Switch to 'Unread'
    await tester.tap(find.text('Unread (1)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Alex sent you a swap offer.'), findsOneWidget);
    expect(find.text('Maria rated your session 5 stars.'), findsNothing);

    // Switch back to 'All'
    await tester.tap(find.text('All (2)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Open overflow menu
    await tester.tap(find.byTooltip('Options'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.text('Clear all notifications'), findsOneWidget);

    await tester.tap(find.text('Mark all as read'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Now switch to 'Unread' filter: should show caught up empty state
    await tester.tap(find.text('Unread (0)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("You're all caught up!"), findsOneWidget);
  });

  testWidgets('swipe-to-dismiss removes notification from list',
      (tester) async {
    final n1 = AppNotification(
      id: 'n1',
      uid: 'user_1',
      message: 'System announcement: server upgraded.',
      type: NotificationType.system,
      createdAt: DateTime.now(),
      isRead: true,
    );

    final repo = FakeNotificationsRepository(initial: [n1]);

    await tester.pumpWidget(buildScreen(repo: repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('System announcement: server upgraded.'), findsOneWidget);

    // Dismiss by dragging left
    await tester.drag(
        find.text('System announcement: server upgraded.'), const Offset(-600, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('System announcement: server upgraded.'), findsNothing);
    expect(find.text('No notifications yet'), findsOneWidget);
  });
}
