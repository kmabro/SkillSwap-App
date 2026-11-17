import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/core/widgets/status_chip.dart';
import 'package:skillswap_mobile/domain/models/exchange_request.dart';
import 'package:skillswap_mobile/features/requests/screens/requests_screen.dart';
import 'package:skillswap_mobile/services/repository_providers.dart';
import 'package:skillswap_mobile/services/repositories/auth_repository.dart';
import 'package:skillswap_mobile/services/repositories/settings_repository.dart';

void main() {
  ExchangeRequest request(String id, {required String status}) {
    return ExchangeRequest(
      id: id,
      senderUid: status == 'incoming' ? 'other' : 'me',
      receiverUid: status == 'incoming' ? 'me' : 'other',
      senderName: 'Other User',
      receiverName: 'My Name',
      offeredSkillId: 'SK_DART',
      offeredSkillName: 'DART',
      requestedSkillId: 'SK_PYTHON',
      requestedSkillName: 'PYTHON',
      createdAt: DateTime(2026, 10, 1),
      updatedAt: DateTime(2026, 10, 2),
    );
  }

  testWidgets('incoming tab lists requests with skill direction and status',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          incomingRequestsProvider.overrideWith(
              (ref) => Stream.value([request('r1', status: 'incoming')])),
          outgoingRequestsProvider
              .overrideWith((ref) => Stream.value(const [])),
          activeRequestsProvider
              .overrideWith((ref) => Stream.value(const [])),
          authStateProvider.overrideWith((ref) => Stream.value(
              const AppAuthUser(
                  uid: 'me', email: 'me@example.com', emailVerified: true))),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ],
        child: const MaterialApp(home: RequestsScreen(initialTabIndex: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Other User'), findsOneWidget);
    // For an incoming request: I teach what was requested (PYTHON),
    // I learn what was offered (DART).
    expect(find.text('You teach · PYTHON'), findsOneWidget);
    expect(find.text('You learn · DART'), findsOneWidget);
    expect(find.byType(RequestStatusChip), findsOneWidget);
  });

  testWidgets('empty incoming tab shows the empty state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          incomingRequestsProvider
              .overrideWith((ref) => Stream.value(const [])),
          outgoingRequestsProvider
              .overrideWith((ref) => Stream.value(const [])),
          activeRequestsProvider
              .overrideWith((ref) => Stream.value(const [])),
          authStateProvider.overrideWith((ref) => Stream.value(
              const AppAuthUser(
                  uid: 'me', email: 'me@example.com', emailVerified: true))),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ],
        child: const MaterialApp(home: RequestsScreen(initialTabIndex: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('No incoming requests'), findsOneWidget);
  });
}
