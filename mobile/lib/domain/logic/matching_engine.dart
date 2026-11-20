import '../enums.dart';
import '../models/skill.dart';
import '../models/user_profile.dart';

/// Options applied while computing match cards (mirror /matches filters).
class MatchFilters {
  const MatchFilters({
    this.availableOnly = false,
    this.skillQuery = '',
    this.category = '',
    this.level,
    this.sort = SortOption.best,
  });

  final bool availableOnly;
  final String skillQuery; // case-insensitive substring on received skills
  final String category; // exact match, '' = all
  final SkillLevel? level; // exact match on the provider's offered level
  final SortOption sort;
}

/// A candidate user with their offered/wanted skill links. Repositories must
/// supply only links whose catalog skill exists and is active (mirrors the
/// web app's requested-side active filter).
class MatchCandidate {
  const MatchCandidate({
    required this.profile,
    required this.offered,
    required this.wanted,
    this.hasAcceptedRequestWithMe = false,
  });

  final UserProfile profile;
  final List<UserSkill> offered;
  final List<UserSkill> wanted;

  /// An accepted exchange already exists (enables "Chat" on the card).
  final bool hasAcceptedRequestWithMe;
}

/// One viable (I teach Y, I receive X) pair with its computed points.
class SkillPairOption {
  const SkillPairOption({
    required this.teachSkill,
    required this.receiveSkill,
    required this.points,
  });

  final UserSkill teachSkill; // my offered skill they want
  final UserSkill receiveSkill; // their offered skill I want
  final int points; // rounded mean of both direction compatibilities
}

/// A computed match card.
class MatchResult {
  const MatchResult({
    required this.candidate,
    required this.receiveOptions,
    required this.teachOptions,
    required this.pairs,
    required this.strength,
    required this.maxPairPoints,
  });

  final MatchCandidate candidate;

  /// Their offered skills that overlap my wanted (post-filter), sorted by name.
  final List<UserSkill> receiveOptions;

  /// My offered skills that overlap their wanted (post-filter), sorted by name.
  final List<UserSkill> teachOptions;

  /// All viable pairs sorted by points desc, then names.
  final List<SkillPairOption> pairs;

  /// clamp(70 + best pair points, 0, 100) — same formula as the web app.
  final int strength;
  final int maxPairPoints;
}

/// Faithful port of the web app's matching algorithm (app.py /matches).
class MatchingEngine {
  const MatchingEngine._();

  /// Level compatibility points (app.py level_compatibility_points):
  /// provider ≥ desired+2 → 30, +1 → 25, equal → 20, provider below → 10.
  static int levelCompatibilityPoints(SkillLevel provider, SkillLevel desired) {
    final diff = provider.weight - desired.weight;
    if (diff >= 2) return 30;
    if (diff == 1) return 25;
    if (diff == 0) return 20;
    return 10;
  }

  /// Comprehensive multi-factor compatibility score (% Match):
  /// 1. Reciprocal Skill Level Compatibility (max 45 pts):
  ///    Points based on teacher level vs learner desired level in both directions,
  ///    plus synergy bonus if there are multiple mutual skill combinations.
  /// 2. Language Compatibility (max 20 pts):
  ///    Checks if peers share spoken languages (or neutral if not configured).
  /// 3. Availability & Schedule Compatibility (max 20 pts):
  ///    Checks candidate availability status (Available/Busy) and overlapping preferred days/times.
  /// 4. Platform Trust & Profile Completeness (max 15 pts):
  ///    Rewards complete profiles and high ratings (with fair baseline for new members).
  static int computeMatchStrength({
    required UserProfile candidate,
    UserProfile? myProfile,
    required SkillPairOption pair,
    int totalPairs = 1,
  }) {
    // 1. Skill & Level compatibility (max 45 pts)
    final skillScore = (pair.points / 30.0 * 38.0) + (totalPairs > 1 ? 7.0 : 3.0);

    // 2. Language compatibility (max 20 pts)
    double languageScore = 15.0; // neutral default
    if (myProfile != null &&
        myProfile.languages.isNotEmpty &&
        candidate.languages.isNotEmpty) {
      final myLangs = myProfile.languages.keys.map((k) => k.trim().toLowerCase()).toSet();
      final theirLangs = candidate.languages.keys.map((k) => k.trim().toLowerCase()).toSet();
      final common = myLangs.intersection(theirLangs);
      if (common.isNotEmpty) {
        languageScore = 20.0;
      } else {
        languageScore = 6.0; // communication friction
      }
    }

    // 3. Availability & Schedule (max 20 pts)
    double statusScore = 6.0;
    switch (candidate.availabilityStatus) {
      case AvailabilityStatus.available:
        statusScore = 10.0;
        break;
      case AvailabilityStatus.busy:
        statusScore = 5.0;
        break;
      case AvailabilityStatus.unavailable:
        statusScore = 1.0;
        break;
    }

    double scheduleScore = 7.0; // neutral default
    if (myProfile != null &&
        myProfile.preferredDays.isNotEmpty &&
        candidate.preferredDays.isNotEmpty) {
      final daysOverlap = myProfile.preferredDays
          .toSet()
          .intersection(candidate.preferredDays.toSet())
          .isNotEmpty;
      final timesOverlap = myProfile.preferredTimes.isNotEmpty &&
              candidate.preferredTimes.isNotEmpty
          ? myProfile.preferredTimes
              .map((t) => t.toLowerCase())
              .toSet()
              .intersection(candidate.preferredTimes.map((t) => t.toLowerCase()).toSet())
              .isNotEmpty
          : true;
      scheduleScore = (daysOverlap ? 6.0 : 2.0) + (timesOverlap ? 4.0 : 1.0);
    }
    final availabilityTotal = (statusScore + scheduleScore).clamp(2.0, 20.0);

    // 4. Trust & Profile Quality (max 15 pts)
    final ratingScore = candidate.averageRating != null
        ? ((candidate.averageRating! / 5.0) * 10.0).clamp(2.0, 10.0)
        : 7.5; // neutral fair starting rating for new users
    int completion = 40;
    if (candidate.hasPhoto) completion += 20;
    if (candidate.bio.trim().isNotEmpty) completion += 15;
    if (candidate.location.trim().isNotEmpty) completion += 15;
    if (candidate.languages.isNotEmpty) completion += 10;
    final completionScore = (completion / 100.0 * 5.0).clamp(1.5, 5.0);
    final trustTotal = (ratingScore + completionScore).clamp(3.0, 15.0);

    final total = skillScore + languageScore + availabilityTotal + trustTotal;
    return total.round().clamp(30, 99);
  }

  /// Compute match cards for [candidates] against my skills.
  ///
  /// Mirrors the web flow: users with no skills at all get no matches; each
  /// candidate must offer at least one of my wanted skills AND want at least
  /// one of my offered skills (reciprocal "Full Match" requirement).
  static List<MatchResult> computeMatches({
    required String myUid,
    required List<UserSkill> myOffered,
    required List<UserSkill> myWanted,
    required List<MatchCandidate> candidates,
    required MatchFilters filters,
  }) {
    if (myOffered.isEmpty && myWanted.isEmpty) return const [];

    final query = filters.skillQuery.trim().toLowerCase();

    final results = <MatchResult>[];
    for (final candidate in candidates) {
      final profile = candidate.profile;

      // Platform-level and block-level exclusions are applied by the
      // repository (they need extra reads); availability filter lives here.
      if (profile.uid == myUid) continue;
      if (profile.isBlocked) continue;
      if (filters.availableOnly && !profile.availabilityStatus.isAvailable) {
        continue;
      }

      final myWantedById = {for (final s in myWanted) s.skillId: s};
      final theirWantedById = {for (final s in candidate.wanted) s.skillId: s};

      // What I would receive: their offered skills that match my wanted list.
      final receiveOptions = candidate.offered.where((theirOffered) {
        final mine = myWantedById[theirOffered.skillId];
        if (mine == null) return false;
        if (query.isNotEmpty &&
            !theirOffered.skillNameUpper.toLowerCase().contains(query)) {
          return false;
        }
        if (filters.category.isNotEmpty && theirOffered.category != filters.category) {
          return false;
        }
        if (filters.level != null && theirOffered.level != filters.level) {
          return false;
        }
        return true;
      }).toList()
        ..sort((a, b) => a.skillNameUpper.compareTo(b.skillNameUpper));

      // What I would teach: my offered skills that match their wanted list.
      final teachOptions = myOffered.where((my) {
        return theirWantedById.containsKey(my.skillId);
      }).toList()
        ..sort((a, b) => a.skillNameUpper.compareTo(b.skillNameUpper));

      // Reciprocal requirement: both directions non-empty.
      if (receiveOptions.isEmpty || teachOptions.isEmpty) continue;

      // Score every (teach, receive) pair.
      final pairs = <SkillPairOption>[];
      var maxPairPoints = 0;
      for (final teach in teachOptions) {
        for (final receive in receiveOptions) {
          final getPoints = levelCompatibilityPoints(
            receive.level, // their offered level
            myWantedById[receive.skillId]!.level, // my wanted level
          );
          final givePoints = levelCompatibilityPoints(
            teach.level, // my offered level
            theirWantedById[teach.skillId]!.level, // their wanted level
          );
          final pairPoints = ((getPoints + givePoints) / 2).round();
          pairs.add(SkillPairOption(
            teachSkill: teach,
            receiveSkill: receive,
            points: pairPoints,
          ));
          if (pairPoints > maxPairPoints) maxPairPoints = pairPoints;
        }
      }

      pairs.sort((a, b) {
        final byPoints = b.points.compareTo(a.points);
        if (byPoints != 0) return byPoints;
        final byReceive = a.receiveSkill.skillNameUpper
            .compareTo(b.receiveSkill.skillNameUpper);
        if (byReceive != 0) return byReceive;
        return a.teachSkill.skillNameUpper.compareTo(b.teachSkill.skillNameUpper);
      });

      final strength = _clamp(70 + maxPairPoints, 0, 100);
      results.add(MatchResult(
        candidate: candidate,
        receiveOptions: receiveOptions,
        teachOptions: teachOptions,
        pairs: pairs,
        strength: strength,
        maxPairPoints: maxPairPoints,
      ));
    }

    _sortResults(results, filters.sort);
    return results;
  }

  static void _sortResults(List<MatchResult> results, SortOption sort) {
    int availabilityRank(AvailabilityStatus s) {
      switch (s) {
        case AvailabilityStatus.available:
          return 3;
        case AvailabilityStatus.busy:
          return 2;
        case AvailabilityStatus.unavailable:
          return 1;
      }
    }

    switch (sort) {
      case SortOption.latest:
        results.sort((a, b) => (b.candidate.profile.createdAt ?? DateTime(1970))
            .compareTo(a.candidate.profile.createdAt ?? DateTime(1970)));
      case SortOption.rating:
        results.sort((a, b) {
          final byRating = (b.candidate.profile.averageRating ?? 0)
              .compareTo(a.candidate.profile.averageRating ?? 0);
          if (byRating != 0) return byRating;
          return b.strength.compareTo(a.strength);
        });
      case SortOption.availability:
        results.sort((a, b) {
          final byAvailability = availabilityRank(b.candidate.profile.availabilityStatus)
              .compareTo(availabilityRank(a.candidate.profile.availabilityStatus));
          if (byAvailability != 0) return byAvailability;
          return b.strength.compareTo(a.strength);
        });
      case SortOption.best:
        results.sort((a, b) {
          final byStrength = b.strength.compareTo(a.strength);
          if (byStrength != 0) return byStrength;
          return b.maxPairPoints.compareTo(a.maxPairPoints);
        });
    }
  }

  static int _clamp(int v, int min, int max) => v < min ? min : (v > max ? max : v);

  /// Homepage "top users" eligibility (web get_ranked_top_user_cards):
  /// eligibility = completion*0.5 + min(100, avg/5*100)*0.3 +
  ///               min(100, completed*10)*0.2, must be ≥ 80.
  /// displayScore = avg*0.4 + completed*0.3 + completion%*0.2.
  static ({double eligibility, double displayScore, bool qualifies})
      topUserEligibility({
    required int profileCompletionPercent,
    required double? averageRating,
    required int completedExchanges,
  }) {
    final ratingComponent =
        _clampDouble((averageRating ?? 0) / 5 * 100, 0, 100);
    final completedComponent = _clampDouble(completedExchanges * 10.0, 0, 100);
    final eligibility = profileCompletionPercent * 0.5 +
        ratingComponent * 0.3 +
        completedComponent * 0.2;
    final displayScore = (averageRating ?? 0) * 0.4 +
        completedExchanges * 0.3 +
        profileCompletionPercent * 0.2;
    return (
      eligibility: eligibility,
      displayScore: displayScore,
      qualifies: eligibility >= 80,
    );
  }

  static double _clampDouble(double v, double min, double max) =>
      v < min ? min : (v > max ? max : v);
}
