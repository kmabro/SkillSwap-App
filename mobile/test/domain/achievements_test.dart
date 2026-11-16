import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/logic/achievements.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';

UserProfile _profile({
  int completedExchanges = 0,
  int offeredCount = 0,
  int wantedCount = 0,
  int receivedRequestCount = 0,
  int ratingSum = 0,
  int ratingCount = 0,
}) {
  return UserProfile(
    uid: 'u1',
    name: 'Ada Lovelace',
    username: 'ada',
    email: 'ada@example.com',
    completedExchanges: completedExchanges,
    offeredCount: offeredCount,
    wantedCount: wantedCount,
    receivedRequestCount: receivedRequestCount,
    ratingSum: ratingSum,
    ratingCount: ratingCount,
  );
}

bool _isUnlocked(AchievementInfo info) => info.unlocked;

AchievementInfo? _infoFor(List<AchievementInfo> list, Achievement key) {
  for (final info in list) {
    if (info.achievement == key) return info;
  }
  return null;
}

void main() {
  group('Achievements.evaluate', () {
    test('returns all six achievements in enum order', () {
      final list = Achievements.evaluate(
          profile: _profile(), completionPercent: 0);
      expect(list.length, 6);
      expect(
        list.map((a) => a.achievement).toList(),
        Achievement.values,
      );
      for (final info in list) {
        expect(info.title, isNotEmpty);
        expect(info.description, isNotEmpty);
        expect(info.icon, isNotNull);
      }
    });

    test('fresh profile unlocks nothing', () {
      final list = Achievements.evaluate(
          profile: _profile(), completionPercent: 0);
      expect(list.every((a) => !a.unlocked), isTrue);
      expect(list.unlocked, isEmpty);
      expect(list.locked.length, 6);
      expect(list.unlockedCount, 0);
    });

    test('firstExchange unlocks at exactly 1 completed exchange', () {
      final locked = _infoFor(
        Achievements.evaluate(profile: _profile(), completionPercent: 0),
        Achievement.firstExchange,
      )!;
      expect(locked.unlocked, isFalse);

      final unlocked = _infoFor(
        Achievements.evaluate(
            profile: _profile(completedExchanges: 1), completionPercent: 0),
        Achievement.firstExchange,
      )!;
      expect(unlocked.unlocked, isTrue);
    });

    test('fiveExchanges boundary: 4 stays locked, 5 unlocks', () {
      final at4 = _infoFor(
        Achievements.evaluate(
            profile: _profile(completedExchanges: 4), completionPercent: 0),
        Achievement.fiveExchanges,
      )!;
      expect(at4.unlocked, isFalse);

      final at5 = _infoFor(
        Achievements.evaluate(
            profile: _profile(completedExchanges: 5), completionPercent: 0),
        Achievement.fiveExchanges,
      )!;
      expect(at5.unlocked, isTrue);

      // 5 exchanges also implies firstExchange.
      final first = _infoFor(
        Achievements.evaluate(
            profile: _profile(completedExchanges: 5), completionPercent: 0),
        Achievement.firstExchange,
      )!;
      expect(first.unlocked, isTrue);
    });

    test('skillCollector counts offered + wanted, unlocks at 5', () {
      final fourSkills = _infoFor(
        Achievements.evaluate(
            profile: _profile(offeredCount: 3, wantedCount: 1),
            completionPercent: 0),
        Achievement.skillCollector,
      )!;
      expect(fourSkills.unlocked, isFalse);

      final fiveSkills = _infoFor(
        Achievements.evaluate(
            profile: _profile(offeredCount: 3, wantedCount: 2),
            completionPercent: 0),
        Achievement.skillCollector,
      )!;
      expect(fiveSkills.unlocked, isTrue);
    });

    test('profilePerfectionist unlocks only at 100 percent', () {
      final almost = _infoFor(
        Achievements.evaluate(
            profile: _profile(), completionPercent: 99),
        Achievement.profilePerfectionist,
      )!;
      expect(almost.unlocked, isFalse);

      final perfect = _infoFor(
        Achievements.evaluate(
            profile: _profile(), completionPercent: 100),
        Achievement.profilePerfectionist,
      )!;
      expect(perfect.unlocked, isTrue);
    });

    test('highlyRated needs rating >= 4.5 AND at least 3 ratings', () {
      AchievementInfo rated({
        required int ratingSum,
        required int ratingCount,
      }) =>
          _infoFor(
            Achievements.evaluate(
              profile: _profile(ratingSum: ratingSum, ratingCount: ratingCount),
              completionPercent: 0,
            ),
            Achievement.highlyRated,
          )!;

      // No ratings at all.
      expect(rated(ratingSum: 0, ratingCount: 0).unlocked, isFalse);
      // Great average but only 2 reviews (18/2 = 9.0 — still locked).
      expect(rated(ratingSum: 18, ratingCount: 2).unlocked, isFalse);
      // Exactly 4.5 average from 4 reviews (18/4) — unlocks.
      expect(rated(ratingSum: 18, ratingCount: 4).unlocked, isTrue);
      // 17/4 = 4.25 — below threshold.
      expect(rated(ratingSum: 17, ratingCount: 4).unlocked, isFalse);
      // 14/3 ≈ 4.67 with 3 reviews — unlocks.
      expect(rated(ratingSum: 14, ratingCount: 3).unlocked, isTrue);
    });

    test('socialButterfly unlocks at 5 received requests', () {
      final at4 = _infoFor(
        Achievements.evaluate(
            profile: _profile(receivedRequestCount: 4), completionPercent: 0),
        Achievement.socialButterfly,
      )!;
      expect(at4.unlocked, isFalse);

      final at5 = _infoFor(
        Achievements.evaluate(
            profile: _profile(receivedRequestCount: 5), completionPercent: 0),
        Achievement.socialButterfly,
      )!;
      expect(at5.unlocked, isTrue);
    });
  });

  group('AchievementInfoListX getters', () {
    test('unlocked/locked partition the full list', () {
      final list = Achievements.evaluate(
        profile: _profile(
          completedExchanges: 1,
          offeredCount: 2,
          wantedCount: 3,
          receivedRequestCount: 5,
        ),
        completionPercent: 40,
      );
      final unlocked = list.unlocked;
      final locked = list.locked;

      expect(unlocked.length, 3); // firstExchange, skillCollector, socialButterfly
      expect(locked.length, 3); // fiveExchanges, profilePerfectionist, highlyRated
      expect(unlocked.every(_isUnlocked), isTrue);
      expect(locked.every((a) => !a.unlocked), isTrue);
      expect(list.unlockedCount, 3);
      expect(unlocked.length + locked.length, list.length);
    });

    test('perfect profile with strong rating unlocks everything', () {
      final list = Achievements.evaluate(
        profile: _profile(
          completedExchanges: 6,
          offeredCount: 4,
          wantedCount: 2,
          receivedRequestCount: 9,
          ratingSum: 24,
          ratingCount: 5, // 4.8 average
        ),
        completionPercent: 100,
      );
      expect(list.unlockedCount, 6);
      expect(list.locked, isEmpty);
    });
  });
}
