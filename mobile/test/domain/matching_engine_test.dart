import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/domain/enums.dart';
import 'package:skillswap_mobile/domain/logic/matching_engine.dart';
import 'package:skillswap_mobile/domain/models/skill.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';

UserProfile _profile(
  String uid, {
  String name = 'User',
  AvailabilityStatus status = AvailabilityStatus.available,
  double? avg,
  int completed = 0,
  bool blocked = false,
  DateTime? createdAt,
}) {
  return UserProfile(
    uid: uid,
    name: name,
    username: uid,
    email: '$uid@example.com',
    availability: status.isAvailable,
    availabilityStatus: status,
    isBlocked: blocked,
    ratingSum: avg == null ? 0 : (avg * 10).round(),
    ratingCount: avg == null ? 0 : 10,
    completedExchanges: completed,
    createdAt: createdAt ?? DateTime(2026, 1, 1),
  );
}

UserSkill _offered(String uid, String name,
        {SkillLevel level = SkillLevel.intermediate,
        String category = 'Other'}) =>
    UserSkill(
        uid: uid,
        skillId: 'SK_$name',
        skillNameUpper: name,
        kind: SkillKind.offered,
        level: level,
        category: category);

UserSkill _wanted(String uid, String name,
        {SkillLevel level = SkillLevel.beginner,
        String category = 'Other'}) =>
    UserSkill(
        uid: uid,
        skillId: 'SK_$name',
        skillNameUpper: name,
        kind: SkillKind.wanted,
        level: level,
        category: category);

void main() {
  group('levelCompatibilityPoints (web level_compatibility_points)', () {
    test('provider 2+ above desired → 30', () {
      expect(
        MatchingEngine.levelCompatibilityPoints(
            SkillLevel.expert, SkillLevel.beginner),
        30);
    });

    test('provider 1 above desired → 25', () {
      expect(
        MatchingEngine.levelCompatibilityPoints(
            SkillLevel.intermediate, SkillLevel.beginner),
        25);
      expect(
        MatchingEngine.levelCompatibilityPoints(
            SkillLevel.expert, SkillLevel.intermediate),
        25);
    });

    test('equal levels → 20', () {
      for (final level in SkillLevel.values) {
        expect(MatchingEngine.levelCompatibilityPoints(level, level), 20);
      }
    });

    test('provider below desired → 10', () {
      expect(
        MatchingEngine.levelCompatibilityPoints(
            SkillLevel.beginner, SkillLevel.intermediate),
        10);
      expect(
        MatchingEngine.levelCompatibilityPoints(
            SkillLevel.beginner, SkillLevel.expert),
        10);
    });
  });

  group('computeMatches', () {
    test('no skills at all → no matches (web parity)', () {
      final results = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: const [],
        myWanted: const [],
        candidates: [
          MatchCandidate(
            profile: _profile('a'),
            offered: [_offered('a', 'PYTHON')],
            wanted: [_wanted('a', 'DART')],
          ),
        ],
        filters: const MatchFilters(),
      );
      expect(results, isEmpty);
    });

    test('reciprocal requirement: both directions needed', () {
      final meOffered = [_offered('me', 'DART')];
      final meWanted = [_wanted('me', 'PYTHON')];

      // Candidate offers PYTHON but wants GUITAR (I don't offer) → no match.
      final oneSided = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: meOffered,
        myWanted: meWanted,
        candidates: [
          MatchCandidate(
            profile: _profile('one'),
            offered: [_offered('one', 'PYTHON')],
            wanted: [_wanted('one', 'GUITAR')],
          ),
        ],
        filters: const MatchFilters(),
      );
      expect(oneSided, isEmpty);

      // Candidate offers PYTHON and wants DART → reciprocal match.
      final full = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: meOffered,
        myWanted: meWanted,
        candidates: [
          MatchCandidate(
            profile: _profile('full'),
            offered: [_offered('full', 'PYTHON')],
            wanted: [_wanted('full', 'DART')],
          ),
        ],
        filters: const MatchFilters(),
      );
      expect(full, hasLength(1));
      expect(full.single.candidate.profile.uid, 'full');
    });

    test('excludes self and platform-blocked candidates', () {
      final results = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: [_offered('me', 'DART')],
        myWanted: [_wanted('me', 'PYTHON')],
        candidates: [
          MatchCandidate(
            profile: _profile('me', name: 'Myself'),
            offered: [_offered('me', 'PYTHON')],
            wanted: [_wanted('me', 'DART')],
          ),
          MatchCandidate(
            profile: _profile('blocked', blocked: true),
            offered: [_offered('blocked', 'PYTHON')],
            wanted: [_wanted('blocked', 'DART')],
          ),
        ],
        filters: const MatchFilters(),
      );
      expect(results, isEmpty);
    });

    test('pair points = rounded mean of both directions; strength = 70 + best',
        () {
      // I want PYTHON at expert level; they offer PYTHON at expert → get 20.
      // They want DART at beginner; I offer DART at expert → give 30.
      // Pair = round((20 + 30)/2) = 25 → strength 95.
      final results = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: [_offered('me', 'DART', level: SkillLevel.expert)],
        myWanted: [_wanted('me', 'PYTHON', level: SkillLevel.expert)],
        candidates: [
          MatchCandidate(
            profile: _profile('c'),
            offered: [_offered('c', 'PYTHON', level: SkillLevel.expert)],
            wanted: [_wanted('c', 'DART', level: SkillLevel.beginner)],
          ),
        ],
        filters: const MatchFilters(),
      );
      expect(results.single.maxPairPoints, 25);
      expect(results.single.strength, 95);
      expect(results.single.pairs.first.points, 25);
    });

    test('filters: skill query, category, level apply to received skills',
        () {
      List<MatchResult> base({
        required String query,
        String category = '',
        SkillLevel? level,
      }) =>
          MatchingEngine.computeMatches(
            myUid: 'me',
            myOffered: [_offered('me', 'DART')],
            myWanted: [
              _wanted('me', 'PYTHON'),
              _wanted('me', 'GUITAR', category: 'Music'),
            ],
            candidates: [
              MatchCandidate(
                profile: _profile('c'),
                offered: [
                  _offered('c', 'PYTHON', category: 'Coding'),
                  _offered('c', 'GUITAR',
                      category: 'Music', level: SkillLevel.expert),
                ],
                wanted: [_wanted('c', 'DART')],
              ),
            ],
            filters: MatchFilters(
                skillQuery: query, category: category, level: level),
          );

      // Query PYT → only PYTHON qualifies → still a card (reciprocal holds).
      expect(base(query: 'PYT'), hasLength(1));
      // Query with no hit on received side → card invalid.
      expect(base(query: 'KUBERNETES'), isEmpty);
      // Category filter.
      expect(base(query: '', category: 'Music'), hasLength(1));
      expect(base(query: '', category: 'Sports'), isEmpty);
      // Level filter: they offer GUITAR at expert; PYTHON at intermediate.
      expect(base(query: '', level: SkillLevel.expert), hasLength(1));
      expect(base(query: '', level: SkillLevel.expert)
              .single
              .receiveOptions
              .map((s) => s.skillNameUpper),
          ['GUITAR']);
    });

    test('availableOnly filter respects availability status', () {
      MatchCandidate candidate(bool available) => MatchCandidate(
            profile: _profile(
              available ? 'ok' : 'busy',
              status: available
                  ? AvailabilityStatus.available
                  : AvailabilityStatus.busy,
            ),
            offered: [_offered(available ? 'ok' : 'busy', 'PYTHON')],
            wanted: [_wanted(available ? 'ok' : 'busy', 'DART')],
          );

      final results = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: [_offered('me', 'DART')],
        myWanted: [_wanted('me', 'PYTHON')],
        candidates: [candidate(true), candidate(false)],
        filters: const MatchFilters(availableOnly: true),
      );
      expect(results, hasLength(1));
      expect(results.single.candidate.profile.uid, 'ok');
    });

    test('sorting options', () {
      MatchCandidate mk(String uid,
          {DateTime? createdAt, double? avg, AvailabilityStatus? s}) {
        return MatchCandidate(
          profile: _profile(uid,
              createdAt: createdAt,
              avg: avg,
              status: s ?? AvailabilityStatus.available),
          offered: [_offered(uid, 'PYTHON')],
          wanted: [_wanted(uid, 'DART')],
        );
      }

      final candidates = [
        mk('new', createdAt: DateTime(2026, 6, 1), avg: 3.0),
        mk('top', createdAt: DateTime(2025, 1, 1), avg: 4.9),
        mk('av', createdAt: DateTime(2026, 1, 1), avg: 3.5,
            s: AvailabilityStatus.unavailable),
      ];

      List<String> uids(MatchFilters f) => MatchingEngine.computeMatches(
            myUid: 'me',
            myOffered: [_offered('me', 'DART')],
            myWanted: [_wanted('me', 'PYTHON')],
            candidates: candidates,
            filters: f,
          ).map((r) => r.candidate.profile.uid).toList();

      expect(uids(const MatchFilters(sort: SortOption.latest)),
          ['new', 'av', 'top']);
      expect(uids(const MatchFilters(sort: SortOption.rating)).first, 'top');
      expect(uids(const MatchFilters(sort: SortOption.availability)).last, 'av');
      // All strengths equal here; best must not crash and keeps everyone.
      expect(uids(const MatchFilters()), hasLength(3));
    });

    test('strength clamped to 100', () {
      final results = MatchingEngine.computeMatches(
        myUid: 'me',
        myOffered: [_offered('me', 'DART', level: SkillLevel.expert)],
        myWanted: [_wanted('me', 'PYTHON', level: SkillLevel.beginner)],
        candidates: [
          MatchCandidate(
            profile: _profile('c'),
            offered: [_offered('c', 'PYTHON', level: SkillLevel.expert)],
            wanted: [_wanted('c', 'DART', level: SkillLevel.beginner)],
          ),
        ],
        filters: const MatchFilters(),
      );
      // get = (expert vs beginner) 30, give = 30 → pair 30 → 100 (clamped).
      expect(results.single.maxPairPoints, 30);
      expect(results.single.strength, 100);
    });
  });

  group('topUserEligibility (web get_ranked_top_user_cards)', () {
    test('qualifies at >= 80 eligibility', () {
      // completion 100*0.5 + rating 100*0.3 + completed 10*10*0.2 = 50+30+20
      final r = MatchingEngine.topUserEligibility(
          profileCompletionPercent: 100, averageRating: 5, completedExchanges: 10);
      expect(r.qualifies, isTrue);
      expect(r.eligibility, 100);
    });

    test('below threshold does not qualify', () {
      final r = MatchingEngine.topUserEligibility(
          profileCompletionPercent: 40, averageRating: 3, completedExchanges: 0);
      // 40*0.5 + 60*0.3 + 0*0.2 = 20+18 = 38
      expect(r.eligibility, 38);
      expect(r.qualifies, isFalse);
    });

    test('rating and completed components capped at 100', () {
      final r = MatchingEngine.topUserEligibility(
          profileCompletionPercent: 100,
          averageRating: 5,
          completedExchanges: 50); // 500 capped to 100
      expect(r.eligibility, 100);
    });
  });
}
