import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/logic/trust_metrics.dart';

void main() {
  group('TrustMetrics.compute (web compute_user_trust_metrics)', () {
    test('no received requests → null response rate (displayed as dash), no badges', () {
      final m = TrustMetrics.compute(
        receivedTotal: 0,
        acceptedTotal: 0,
        completedTotal: 0,
        participationTotal: 0,
        averageRating: null,
      );
      expect(m.responseRate, isNull);
      expect(m.completionRate, isNull);
      expect(m.badges, isEmpty);
    });

    test('Trusted User: response >= 80, completion >= 60, rating >= 4', () {
      final yes = TrustMetrics.compute(
        receivedTotal: 10,
        acceptedTotal: 9,
        completedTotal: 7,
        participationTotal: 10,
        averageRating: 4.5,
      );
      expect(yes.responseRate, 90);
      expect(yes.completionRate, closeTo(77.8, 0.1));
      expect(yes.isTrustedUser, isTrue);

      // Rating below 4 disqualifies.
      final noRating = TrustMetrics.compute(
        receivedTotal: 10,
        acceptedTotal: 10,
        completedTotal: 10,
        participationTotal: 10,
        averageRating: 3.9,
      );
      expect(noRating.isTrustedUser, isFalse);

      // Completion below 60 disqualifies.
      final noCompletion = TrustMetrics.compute(
        receivedTotal: 10,
        acceptedTotal: 10,
        completedTotal: 5,
        participationTotal: 10,
        averageRating: 4.9,
      );
      expect(noCompletion.isTrustedUser, isFalse);

      // Response below 80 disqualifies.
      final noResponse = TrustMetrics.compute(
        receivedTotal: 10,
        acceptedTotal: 7,
        completedTotal: 7,
        participationTotal: 10,
        averageRating: 4.9,
      );
      expect(noResponse.isTrustedUser, isFalse);
    });

    test('Top Exchanger: 5+ completed OR (completion >= 70 and 5+ requests)',
        () {
      final byCount = TrustMetrics.compute(
        receivedTotal: 100,
        acceptedTotal: 100,
        completedTotal: 5,
        participationTotal: 100,
        averageRating: null,
      );
      expect(byCount.isTopExchanger, isTrue);

      final byRate = TrustMetrics.compute(
        receivedTotal: 5,
        acceptedTotal: 5,
        completedTotal: 4, // 80% ≥ 70%, participation 5 ≥ 5
        participationTotal: 5,
        averageRating: null,
      );
      expect(byRate.isTopExchanger, isTrue);

      final neither = TrustMetrics.compute(
        receivedTotal: 4,
        acceptedTotal: 4,
        completedTotal: 3,
        participationTotal: 4,
        averageRating: null,
      );
      expect(neither.isTopExchanger, isFalse);
    });
  });

  group('Presence.label (web build_presence_label)', () {
    final now = DateTime(2026, 10, 24, 12, 0, 0);

    test('null last seen', () {
      expect(Presence.label(null, now), 'Last seen a while ago');
    });

    test('active now under 90 seconds', () {
      expect(Presence.label(now.subtract(const Duration(seconds: 30)), now),
          'Active now');
      expect(Presence.label(now.subtract(const Duration(seconds: 89)), now),
          'Active now');
    });

    test('minutes and hours', () {
      expect(
          Presence.label(
              now.subtract(const Duration(minutes: 5)), now),
          '5 minutes ago');
      expect(
          Presence.label(now.subtract(const Duration(hours: 3)), now),
          '3 hours ago');
    });

    test('falls back to a Last seen date-time', () {
      final old = DateTime(2026, 9, 1, 8, 5);
      expect(Presence.label(old, now), 'Last seen 2026-09-01 08:05');
    });
  });

  group('ProfileCompletion.percent (web weights)', () {
    test('empty profile scores zero', () {
      expect(
        ProfileCompletion.percent(
          hasPhoto: false,
          hasBio: false,
          hasLocation: false,
          offeredSkillCount: 0,
          wantedSkillCount: 0,
        ),
        0,
      );
    });

    test(
        'weights: photo 20 + bio 20 + offered 15 + wanted 15 + location 10 + languages 10 + session preferences 10',
        () {
      expect(
        ProfileCompletion.percent(
          hasPhoto: true,
          hasBio: true,
          hasLocation: true,
          offeredSkillCount: 1,
          wantedSkillCount: 1,
          hasLanguages: true,
          hasSessionPreferences: true,
        ),
        100,
      );
      expect(
        ProfileCompletion.percent(
          hasPhoto: true,
          hasBio: false,
          hasLocation: false,
          offeredSkillCount: 0,
          wantedSkillCount: 7, // only presence matters, not count
        ),
        35, // 20 photo + 15 wanted
      );
    });
  });
}
