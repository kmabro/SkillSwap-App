import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/core/widgets/status_chip.dart';
import 'package:skillswap_mobile/core/widgets/user_widgets.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';

void main() {
  group('RequestStatusChip', () {
    testWidgets('renders label for every status', (tester) async {
      for (final status in RequestStatus.values) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: RequestStatusChip(status: status)),
        ));
        expect(find.text(status.label), findsOneWidget);
      }
    });
  });

  group('AvailabilityBadge', () {
    testWidgets('shows status label', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: AvailabilityBadge(status: AvailabilityStatus.busy)),
      ));
      expect(find.text('Busy'), findsOneWidget);
    });
  });

  group('SkillChip', () {
    testWidgets('shows name and optional level', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SkillChip(label: 'PYTHON')),
      ));
      expect(find.text('Python'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SkillChip(label: 'DART', level: SkillLevel.expert)),
      ));
      expect(find.text('Dart · Expert'), findsOneWidget);
    });
  });

  group('UserAvatar', () {
    testWidgets('falls back to initials when no photo', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: UserAvatar(
            radius: 24,
            profile: UserProfile(
              uid: 'u1',
              name: 'Ada Lovelace',
              username: 'ada',
              email: 'ada@example.com',
            ),
          ),
        ),
      ));
      expect(find.text('AL'), findsOneWidget);
    });

    testWidgets('single-word names use up to two letters', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: UserAvatar(
            radius: 24,
            profile: UserProfile(
              uid: 'u1',
              name: 'Grace',
              username: 'grace',
              email: 'grace@example.com',
            ),
          ),
        ),
      ));
      expect(find.text('GR'), findsOneWidget);
    });
  });
}
