/// Trust metrics ported from the web app (compute_user_trust_metrics):
/// computed from received requests only.
class TrustMetrics {
  const TrustMetrics({
    this.responseRate,
    this.completionRate,
    required this.badges,
  });

  /// Percent of received requests that were accepted or responded to (0–100, null when none received).
  final double? responseRate;

  /// Completed ÷ accepted (0–100), null when nothing accepted.
  final double? completionRate;

  final Set<TrustBadge> badges;

  bool get isTrustedUser => badges.contains(TrustBadge.trustedUser);

  bool get isTopExchanger => badges.contains(TrustBadge.topExchanger);

  static TrustMetrics compute({
    required int receivedTotal,
    required int acceptedTotal,
    required int completedTotal,
    required int participationTotal,
    required double? averageRating,
  }) {
    final double? responseRate = receivedTotal == 0
        ? null
        : ((acceptedTotal / receivedTotal) * 100).clamp(0.0, 100.0);
    final completionRate =
        acceptedTotal == 0 ? null : (completedTotal / acceptedTotal) * 100;

    final badges = <TrustBadge>{};
    final completionForBadge = completionRate ?? 0;
    final responseForBadge = responseRate ?? 0.0;
    if (responseForBadge >= 80 &&
        completionForBadge >= 60 &&
        (averageRating ?? 0) >= 4) {
      badges.add(TrustBadge.trustedUser);
    }
    if (completedTotal >= 5 ||
        (completionForBadge >= 70 && participationTotal >= 5)) {
      badges.add(TrustBadge.topExchanger);
    }
    return TrustMetrics(
      responseRate: responseRate,
      completionRate: completionRate,
      badges: badges,
    );
  }
}

enum TrustBadge { trustedUser, topExchanger }

/// Presence labels ported from build_presence_label: Active now < 90 s;
/// then just now / minutes / hours; otherwise a date-time stamp.
class Presence {
  const Presence._();

  static String label(DateTime? lastSeenAt, DateTime now) {
    if (lastSeenAt == null) return 'Last seen a while ago';
    final diff = now.difference(lastSeenAt);
    if (diff.inSeconds < 90) return 'Active now';
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes;
      return '$m minute${m == 1 ? '' : 's'} ago';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return '$h hour${h == 1 ? '' : 's'} ago';
    }
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return 'Last seen ${lastSeenAt.year}-${twoDigits(lastSeenAt.month)}-'
        '${twoDigits(lastSeenAt.day)} ${twoDigits(lastSeenAt.hour)}:'
        '${twoDigits(lastSeenAt.minute)}';
  }
}

/// Profile completion weights:
/// photo 20 + bio 20 + offered 15 + wanted 15 + location 10 + languages 10 + session preferences 10 = 100.
class ProfileCompletion {
  const ProfileCompletion._();

  static int percent({
    required bool hasPhoto,
    required bool hasBio,
    required bool hasLocation,
    required int offeredSkillCount,
    required int wantedSkillCount,
    bool hasLanguages = false,
    bool hasSessionPreferences = false,
  }) {
    var score = 0;
    if (hasPhoto) score += 20;
    if (hasBio) score += 20;
    if (offeredSkillCount > 0) score += 15;
    if (wantedSkillCount > 0) score += 15;
    if (hasLocation) score += 10;
    if (hasLanguages) score += 10;
    if (hasSessionPreferences) score += 10;
    return score;
  }
}
