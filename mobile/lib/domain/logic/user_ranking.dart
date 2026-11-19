import '../models/user_profile.dart';
import 'trust_metrics.dart';

/// Community sorting options for the Explore page.
enum CommunitySortOption {
  recommended('Top Ranked'),
  rating('Highest Rated'),
  exchanges('Most Exchanges'),
  nameAsc('Name: A–Z'),
  nameDesc('Name: Z–A');

  const CommunitySortOption(this.label);
  final String label;
}

/// Dynamic composite ranking for community members:
/// Combines completed exchanges (35%), rating (25%), response rate (15%),
/// profile completeness (15%), and real-time active boost (10%).
class UserRanking {
  const UserRanking._();

  static double score(UserProfile profile) {
    // 1. Exchanges score: up to 35 points (saturates at 10 exchanges)
    final exchangesScore = (profile.completedExchanges * 3.5).clamp(0.0, 35.0);

    // 2. Rating score: up to 25 points
    final double ratingScore;
    if (profile.averageRating != null && profile.ratingCount > 0) {
      ratingScore = (profile.averageRating! / 5.0) * 25.0;
    } else {
      ratingScore = 12.5; // neutral baseline
    }

    // 3. Response rate score: up to 15 points
    final double responseScore;
    if (profile.receivedRequestCount > 0) {
      final rate = (profile.acceptedRequestCount / profile.receivedRequestCount)
          .clamp(0.0, 1.0);
      responseScore = rate * 15.0;
    } else {
      responseScore = 10.0; // neutral baseline
    }

    // 4. Profile completeness score: up to 15 points
    final completion = ProfileCompletion.percent(
      hasPhoto: profile.hasPhoto,
      hasBio: profile.bio.trim().isNotEmpty,
      hasLocation: profile.location.trim().isNotEmpty,
      offeredSkillCount: profile.offeredCount,
      wantedSkillCount: profile.wantedCount,
      hasLanguages: profile.languages.isNotEmpty,
      hasSessionPreferences: profile.preferredDays.isNotEmpty ||
          profile.preferredTimes.isNotEmpty,
    );
    final completionScore = (completion / 100.0) * 15.0;

    // 5. Active boost: up to 10 points
    final double activityScore;
    if (profile.isOnline) {
      activityScore = 10.0;
    } else if (profile.lastSeenAt != null &&
        DateTime.now().difference(profile.lastSeenAt!).abs().inHours < 24) {
      activityScore = 5.0;
    } else {
      activityScore = 0.0;
    }

    return exchangesScore +
        ratingScore +
        responseScore +
        completionScore +
        activityScore;
  }

  /// Sort a list of user profiles according to [option].
  static List<UserProfile> sort(
      List<UserProfile> profiles, CommunitySortOption option) {
    final list = List<UserProfile>.from(profiles);
    switch (option) {
      case CommunitySortOption.recommended:
        list.sort((a, b) {
          final sA = score(a);
          final sB = score(b);
          if (sA != sB) return sB.compareTo(sA);
          return b.completedExchanges.compareTo(a.completedExchanges);
        });
        break;
      case CommunitySortOption.rating:
        list.sort((a, b) {
          final rA = a.averageRating ?? 0.0;
          final rB = b.averageRating ?? 0.0;
          if (rA != rB) return rB.compareTo(rA);
          return b.ratingCount.compareTo(a.ratingCount);
        });
        break;
      case CommunitySortOption.exchanges:
        list.sort((a, b) {
          final c = b.completedExchanges.compareTo(a.completedExchanges);
          if (c != 0) return c;
          return (b.averageRating ?? 0).compareTo(a.averageRating ?? 0);
        });
        break;
      case CommunitySortOption.nameAsc:
        list.sort((a, b) =>
            a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        break;
      case CommunitySortOption.nameDesc:
        list.sort((a, b) =>
            b.name.toLowerCase().compareTo(a.name.toLowerCase()));
        break;
    }
    return list;
  }
}
