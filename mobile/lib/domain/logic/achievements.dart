import '../models/user_profile.dart';

/// SkillSwap achievements, computed from a profile snapshot plus the
/// profile-completion percent (weights in `ProfileCompletion`). Pure Dart,
/// like trust_metrics.dart — no Material imports; the UI maps
/// [AchievementIcon] to real icons (see profile_screen.dart).
enum Achievement {
  firstExchange,
  fiveExchanges,
  skillCollector,
  profilePerfectionist,
  highlyRated,
  socialButterfly,
}

/// Semantic icon keys so the domain layer stays free of Material imports.
enum AchievementIcon { swapHoriz, emojiEvents, category, autoAwesome, star, groups }

class AchievementInfo {
  const AchievementInfo({
    required this.achievement,
    required this.title,
    required this.description,
    required this.icon,
    required this.unlocked,
  });

  final Achievement achievement;
  final String title;
  final String description;
  final AchievementIcon icon;
  final bool unlocked;
}

class Achievements {
  Achievements._();

  /// Evaluates every achievement against [profile] and its
  /// [completionPercent] (0–100, from `ProfileCompletion.percent`).
  static List<AchievementInfo> evaluate({
    required UserProfile profile,
    required int completionPercent,
  }) {
    final rating = profile.averageRating;
    return [
      AchievementInfo(
        achievement: Achievement.firstExchange,
        title: 'First Exchange',
        description: 'Complete your first skill exchange.',
        icon: AchievementIcon.swapHoriz,
        unlocked: profile.completedExchanges >= 1,
      ),
      AchievementInfo(
        achievement: Achievement.fiveExchanges,
        title: 'Five Exchanges',
        description: 'Complete 5 skill exchanges.',
        icon: AchievementIcon.emojiEvents,
        unlocked: profile.completedExchanges >= 5,
      ),
      AchievementInfo(
        achievement: Achievement.skillCollector,
        title: 'Skill Collector',
        description: 'List 5 skills across what you teach and want to learn.',
        icon: AchievementIcon.category,
        unlocked: profile.offeredCount + profile.wantedCount >= 5,
      ),
      AchievementInfo(
        achievement: Achievement.profilePerfectionist,
        title: 'Profile Perfectionist',
        description: 'Reach 100% profile completion.',
        icon: AchievementIcon.autoAwesome,
        unlocked: completionPercent >= 100,
      ),
      AchievementInfo(
        achievement: Achievement.highlyRated,
        title: 'Highly Rated',
        description: 'Hold a 4.5+ average rating from at least 3 reviews.',
        icon: AchievementIcon.star,
        unlocked:
            rating != null && rating >= 4.5 && profile.ratingCount >= 3,
      ),
      AchievementInfo(
        achievement: Achievement.socialButterfly,
        title: 'Social Butterfly',
        description: 'Receive 5 exchange requests from others.',
        icon: AchievementIcon.groups,
        unlocked: profile.receivedRequestCount >= 5,
      ),
    ];
  }
}

/// Unlocked / locked views over an `evaluate` result.
extension AchievementInfoListX on List<AchievementInfo> {
  List<AchievementInfo> get unlocked =>
      where((a) => a.unlocked).toList(growable: false);

  List<AchievementInfo> get locked =>
      where((a) => !a.unlocked).toList(growable: false);

  int get unlockedCount => unlocked.length;
}
