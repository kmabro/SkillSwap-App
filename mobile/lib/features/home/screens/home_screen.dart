import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/floating_orb.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/logic/user_ranking.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';
import '../widgets/dashboard_extras.dart';

/// Home — the app's front door. A gradient hero header (greeting, avatar,
/// availability, profile strength) flows into quick stats, a matches CTA
/// and the dashboard sections. Everything animates in on first paint.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final unreadNotifications =
        ref.watch(unreadNotificationsCountProvider).value ?? 0;
    final incoming = ref.watch(incomingRequestsProvider).value ?? const [];
    final outgoing = ref.watch(outgoingRequestsProvider).value ?? const [];
    final allRequests = [...incoming, ...outgoing];

    if (me == null) {
      return const Scaffold(body: _HomeBootGate());
    }

    return Scaffold(
      body: MeshAtmosphere(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(meProvider);
            ref.invalidate(incomingRequestsProvider);
            ref.invalidate(outgoingRequestsProvider);
            ref.invalidate(topUsersProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            addAutomaticKeepAlives: false,
            children: [
              _HeroHeader(me: me, unreadNotifications: unreadNotifications),
              const SizedBox(height: 14),
              FadeIn(
                delay: const Duration(milliseconds: 90),
                child: _QuickStats(incoming: incoming, me: me),
              ),
              const SizedBox(height: 10),
              FadeIn(
                delay: const Duration(milliseconds: 110),
                child: _HomeProfileCompletionCard(profile: me),
              ),
              const SizedBox(height: 10),
              FadeIn(
                delay: const Duration(milliseconds: 130),
                child: _StreakPill(requests: allRequests),
              ),
              const SizedBox(height: 12),
              // AI Matchmaker: always featured on Home to guide users into Explore Matches
              const FadeIn(
                delay: Duration(milliseconds: 160),
                child: _MatchesBanner(),
              ),
              const SizedBox(height: 14),
              const FadeIn(
                delay: Duration(milliseconds: 200),
                child: _DashActions(),
              ),
              if (allRequests.isNotEmpty) ...[
                const SizedBox(height: 16),
                FadeIn(
                  delay: const Duration(milliseconds: 240),
                  child:
                      WeeklySummaryCard(requests: allRequests, myUid: me.uid),
                ),
                FadeIn(
                  delay: const Duration(milliseconds: 280),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: RecentFeedbackCard(myUid: me.uid),
                  ),
                ),
                FadeIn(
                  delay: const Duration(milliseconds: 320),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: RecentActivityCard(
                      requests: allRequests,
                      myUid: me.uid,
                      onOpen: (r) => context.push('/requests/${r.id}'),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FadeIn(
                delay: const Duration(milliseconds: 360),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(
                      title: 'Top exchangers',
                      subtitle: 'Highest rated people this month',
                      icon: Icons.emoji_events_rounded,
                      actionLabel: 'Leaderboard',
                      onAction: () => context.push('/leaderboard'),
                    ),
                    const _TopUsers(),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const FadeIn(
                delay: Duration(milliseconds: 400),
                child: _CommunityPillarsSection(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── quick search ──

// ───────────────────────────────────────────────────── streaks & goals ──

/// "🔥 3-week exchange streak · weekly goal reached" — computed live from
/// the user's completed exchanges (Monday-based weeks).
class _StreakPill extends StatelessWidget {
  const _StreakPill({required this.requests});

  final List<ExchangeRequest> requests;

  static DateTime _weekStart(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  @override
  Widget build(BuildContext context) {
    final completedAts = <DateTime>[
      for (final r in requests)
        if (r.status == RequestStatus.completed && r.sessionCompletedAt != null)
          r.sessionCompletedAt!.toLocal(),
    ];
    if (completedAts.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final thisWeek = _weekStart(DateTime.now());
    final weeksWithActivity = <DateTime>{
      for (final d in completedAts) _weekStart(d),
    };

    var streak = 0;
    var cursor = weeksWithActivity.contains(thisWeek)
        ? thisWeek
        : thisWeek.add(const Duration(days: -7));
    while (weeksWithActivity.contains(cursor)) {
      streak++;
      cursor = cursor.add(const Duration(days: -7));
    }

    const goal = 1;
    final thisWeekCount =
        completedAts.where((d) => _weekStart(d) == thisWeek).length;
    final goalProgress = thisWeekCount >= goal;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? AppTheme.darkSurface.withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : AppTheme.primaryColor.withValues(alpha: 0.15),
            width: 1.1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: isDark ? 0.20 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: streak > 0
                      ? [const Color(0xFFFF8A70), const Color(0xFFFFB547)]
                      : [AppTheme.primaryColor, AppTheme.secondaryColor],
                ),
              ),
              child: Text(
                streak > 0 ? '🔥' : '🎯',
                style: const TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              streak > 1
                  ? '$streak-week exchange streak'
                  : 'Weekly exchange streak',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: goalProgress
                    ? AppTheme.successColor.withValues(alpha: 0.14)
                    : AppTheme.primaryColor.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: goalProgress
                      ? AppTheme.successColor.withValues(alpha: 0.35)
                      : AppTheme.primaryColor.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: Text(
                goalProgress
                    ? 'Goal reached 🎉'
                    : '$thisWeekCount/$goal to goal',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: goalProgress
                      ? AppTheme.successColor
                      : AppTheme.primaryColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────── hero ──

class _HeroHeader extends ConsumerWidget {
  const _HeroHeader({required this.me, required this.unreadNotifications});

  final UserProfile me;
  final int unreadNotifications;

  Future<void> _cycleAvailability(BuildContext context, WidgetRef ref) async {
    final next = switch (me.availabilityStatus) {
      AvailabilityStatus.available => AvailabilityStatus.busy,
      AvailabilityStatus.busy => AvailabilityStatus.unavailable,
      AvailabilityStatus.unavailable => AvailabilityStatus.available,
    };
    Haptics.selection();
    try {
      await ref
          .read(userRepositoryProvider)
          .updateProfile(me.uid, availabilityStatus: next);
    } catch (e) {
      if (context.mounted) showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final dayGreeting = hour >= 5 && hour < 12
        ? 'Good morning'
        : hour >= 12 && hour < 17
            ? 'Good afternoon'
            : hour >= 17 && hour < 21
                ? 'Good evening'
                : 'Good night';

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: AppGradients.brandDeep,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Stack(
        children: [
          // Ambient light blooms + two slow-drifting orbs give the gradient
          // gentle, alive depth without real 3D assets.
          const Positioned(
            top: -80,
            right: -60,
            child: FloatingOrb(
              size: 220,
              color: Colors.white,
              alpha: 0.16,
              drift: Offset(10, 14),
              duration: Duration(seconds: 8),
            ),
          ),
          const Positioned(
            bottom: -110,
            left: -70,
            child: FloatingOrb(
              size: 200,
              color: AppTheme.secondaryColor,
              alpha: 0.32,
              drift: Offset(14, 10),
              duration: Duration(seconds: 9),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: identity + actions.
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => context.push('/profile/edit'),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.9),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: UserAvatar(profile: me, radius: 22),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOutCubic,
                          builder: (context, t, child) => Opacity(
                            opacity: t,
                            child: Transform.translate(
                              offset: Offset(8 * (1 - t), 0),
                              child: child,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$dayGreeting,',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white
                                          .withValues(alpha: 0.78))),
                              Text(me.name.split(' ').first,
                                  style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      height: 1.15,
                                      color: Colors.white)),
                            ],
                          ),
                        ),
                      ),
                      _HeaderAction(
                        tooltip: 'Notifications',
                        icon: Icons.notifications_none_rounded,
                        badgeCount: unreadNotifications > 0
                            ? unreadNotifications
                            : null,
                        onTap: () => context.push('/notifications'),
                      ),
                      const SizedBox(width: 10),
                      _HeaderAction(
                        tooltip: 'SkillSwap Assistant',
                        icon: Icons.smart_toy_outlined,
                        onTap: () => context.push('/assistant'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Availability + standing row.
                  Row(
                    children: [
                      // Tappable status pill — cycles Available → Busy → Unavailable.
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _cycleAvailability(context, ref),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              NeonPulseDot(
                                size: 7,
                                color: switch (me.availabilityStatus) {
                                  AvailabilityStatus.available =>
                                    AppTheme.onBrandSuccess,
                                  AvailabilityStatus.busy =>
                                    AppTheme.onBrandWarning,
                                  AvailabilityStatus.unavailable =>
                                    Colors.white60,
                                },
                              ),
                              const SizedBox(width: 7),
                              Text(me.availabilityStatus.label,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white)),
                              const SizedBox(width: 4),
                              Icon(Icons.swap_horiz_rounded,
                                  size: 13,
                                  color: Colors.white.withValues(alpha: 0.70)),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (me.averageRating != null)
                        _HeroMetaPill(
                          icon: Icons.star_rounded,
                          iconColor: AppTheme.onBrandStar,
                          label: me.averageRating!.toStringAsFixed(1),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular glass action button on the hero header (notifications, assistant).
class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.badgeCount,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.15),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Center(
              child: badgeCount == null
                  ? Icon(icon, size: 20, color: Colors.white)
                  : Badge(
                      isLabelVisible: badgeCount! > 0,
                      label: Text('$badgeCount'),
                      backgroundColor: Colors.white,
                      textColor: AppTheme.primaryColor,
                      child: Icon(icon, size: 20, color: Colors.white),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact glass pill for hero meta (rating, swaps).
class _HeroMetaPill extends StatelessWidget {
  const _HeroMetaPill({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: iconColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────────────────────────────────────────── quick stats ──

class _QuickStats extends StatelessWidget {
  const _QuickStats({required this.incoming, required this.me});

  final List<ExchangeRequest> incoming;
  final UserProfile me;

  @override
  Widget build(BuildContext context) {
    final pendingCount = incoming.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: _StatCard(
              icon: Icons.inbox_rounded,
              label: 'Pending',
              value: pendingCount.toDouble(),
              onTap: () => context.go('/requests?tab=0'),
              primaryTint: const Color(0xFF7515D5),
              secondaryTint: const Color(0xFFA020F0),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              icon: Icons.swap_horiz_rounded,
              label: 'Swaps done',
              value: me.completedExchanges.toDouble(),
              onTap: () => context.go('/requests?tab=2'),
              primaryTint: const Color(0xFFA020F0),
              secondaryTint: const Color(0xFFC9A0F5),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              icon: Icons.star_rounded,
              label: 'Rating',
              value: me.averageRating,
              fallback: '—',
              decimals: 1,
              onTap: () => context.go('/profile'),
              primaryTint: const Color(0xFF6B21A8),
              secondaryTint: const Color(0xFFA855F7),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.primaryTint,
    required this.secondaryTint,
    this.onTap,
    this.decimals = 0,
    this.fallback,
  });

  final IconData icon;
  final String label;
  final double? value;
  final Color primaryTint;
  final Color secondaryTint;
  final VoidCallback? onTap;
  final int decimals;
  final String? fallback;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return BentoCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      radius: 18,
      accentGlow: primaryTint,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            ThreeDIconPlate(
              icon: icon,
              size: 36,
              primaryColor: primaryTint,
              secondaryColor: secondaryTint,
              elevation: 4,
            ),
            const SizedBox(height: 8),
            CountUpNumber(
              value: value,
              decimals: decimals,
              fallback: fallback ?? '—',
              style: const TextStyle(
                fontSize: 19,
                height: 1.05,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: dark ? 0.65 : 0.55),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── matches CTA ──

/// "Find your matches" visual centerpiece — 2026 Bento feature card with
/// animated 3D visual, energetic violet glow, and glowing CTA pill.
class _MatchesBanner extends StatelessWidget {
  const _MatchesBanner();

  @override
  Widget build(BuildContext context) {
    return _HomeCta(
      icon: Icons.auto_awesome,
      title: 'Find your matches',
      subtitle: 'Discover people who want what you teach and offer what you need',
      onTap: () => context.go('/explore?tab=matches'),
      showVisual: true,
    );
  }
}

/// Shared primary call-to-action for the dashboard: 2026 Bento feature card with
/// specular borders, 3D artwork, and luminous gradient depth.
class _HomeCta extends StatelessWidget {
  const _HomeCta({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.showVisual = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showVisual;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: PressableScale(
        onTap: () {
          Haptics.light();
          onTap();
        },
        child: Container(
          clipBehavior: Clip.antiAlias,
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF6510B8),
                Color(0xFF821DD6),
                Color(0xFFA020F0),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.28),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryColor.withValues(alpha: 0.38),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: AppTheme.secondaryColor.withValues(alpha: 0.25),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Ambient floating 3D neon bloom
              const Positioned(
                top: -30,
                right: 20,
                child: FloatingOrb(
                  size: 110,
                  color: Colors.white,
                  alpha: 0.18,
                  drift: Offset(10, 8),
                  duration: Duration(seconds: 6),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome,
                                  size: 12, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'AI MATCHMAKER',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.6,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Explore matches',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              SizedBox(width: 5),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 14,
                                color: AppTheme.primaryColor,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showVisual)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: ThreeDMatchVisual(height: 90),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────── quick actions ──

/// My skills — dedicated modern action card with 3D icon and clear CTA.
class _DashActions extends StatelessWidget {
  const _DashActions();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: BentoCard(
        onTap: () => context.push('/profile/skills'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        radius: 20,
        accentGlow: AppTheme.primaryColor,
        child: Row(
          children: [
            const ThreeDIconPlate(
              icon: Icons.school_rounded,
              size: 38,
              primaryColor: AppTheme.primaryColor,
              secondaryColor: AppTheme.secondaryColor,
              elevation: 3,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'My skills',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Manage what you teach and want to learn',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: isDark ? 0.65 : 0.55),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppTheme.primaryColor.withValues(alpha: 0.08),
              ),
              child: const Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: AppTheme.primaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────── top users ──

/// Horizontal rail of compact profile cards for this month's top exchangers.
class _TopUsers extends ConsumerWidget {
  const _TopUsers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final top = ref.watch(topUsersProvider);
    final theme = Theme.of(context);
    return top.when(
      loading: () => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              const Expanded(
                child: SkeletonBox(height: 148, radius: 20),
              ),
            ],
          ],
        ),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: Text('$e',
            style: TextStyle(color: theme.colorScheme.error, fontSize: 12.5)),
      ),
      data: (allUsers) {
        final hidden =
            ref.watch(reportedTargetsProvider).value ?? const <String>{};
        final myUid = ref.watch(currentUidProvider);
        final seen = <String>{};
        final users = allUsers
            .where((u) =>
                u.uid != myUid &&
                !hidden.contains(u.uid) &&
                seen.add(u.uid))
            .toList();
        final rankedUsers =
            UserRanking.sort(users, CommunitySortOption.recommended);

        if (rankedUsers.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            child: PressableScale(
              onTap: () => context.push('/leaderboard'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.darkSurface.withValues(alpha: 0.85)
                      : Colors.white.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                child: Row(
                  children: [
                    const ThreeDIconPlate(
                      icon: Icons.emoji_events_rounded,
                      primaryColor: AppTheme.primaryColor,
                      secondaryColor: AppTheme.secondaryColor,
                      size: 28,
                      elevation: 1,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Be the first to rank on the leaderboard!',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        final shown = rankedUsers.take(8).toList();
        return SizedBox(
          height: 164,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            scrollDirection: Axis.horizontal,
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) =>
                _TopUserCard(user: shown[i], rank: i + 1),
          ),
        );
      },
    );
  }
}

/// Compact horizontal profile card: avatar, rank badge, name, rating, swaps.
class _TopUserCard extends StatelessWidget {
  const _TopUserCard({required this.user, required this.rank});

  final UserProfile user;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final (rankGradient, rankShadowColor, rankLabel) = switch (rank) {
      1 => (
          const [Color(0xFFFFD700), Color(0xFFFFA500)],
          const Color(0xFFFFB547),
          '#1 GOLD'
        ),
      2 => (
          const [Color(0xFFE0E0E0), Color(0xFFA8B5C4)],
          const Color(0xFFA8B5C4),
          '#2 SILVER'
        ),
      3 => (
          const [Color(0xFFE5A87B), Color(0xFFCD8C5C)],
          const Color(0xFFCD8C5C),
          '#3 BRONZE'
        ),
      _ => (
          [
            theme.colorScheme.onSurface.withValues(alpha: 0.15),
            theme.colorScheme.onSurface.withValues(alpha: 0.25)
          ],
          Colors.transparent,
          '#$rank'
        ),
    };

    return PressableScale(
      onTap: () => context.push('/users/${user.uid}'),
      child: Container(
        width: 144,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark
              ? AppTheme.darkSurface.withValues(alpha: 0.90)
              : Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.85),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            if (rank <= 3)
              BoxShadow(
                color: rankShadowColor.withValues(alpha: isDark ? 0.25 : 0.15),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: rank <= 3
                        ? LinearGradient(
                            colors: rankGradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    boxShadow: rank <= 3
                        ? [
                            BoxShadow(
                              color: rankShadowColor.withValues(alpha: 0.40),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: UserAvatar(profile: user, radius: 18),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: rankGradient,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: rank <= 3
                        ? [
                            BoxShadow(
                              color: rankShadowColor.withValues(alpha: 0.40),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    rankLabel,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                      color: rank <= 3
                          ? Colors.black87
                          : (isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              user.name.split(' ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '@${user.username}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
            const Spacer(),
            Row(
              children: [
                const Icon(Icons.star_rounded,
                    size: 14, color: AppTheme.warningColor),
                const SizedBox(width: 3),
                Text(
                  user.averageRating?.toStringAsFixed(1) ?? '—',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
                const Spacer(),
                Text(
                  '${user.completedExchanges} swaps',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────── profile completion ──

class _HomeProfileCompletionCard extends StatelessWidget {
  const _HomeProfileCompletionCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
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

    if (completion >= 100) return const SizedBox.shrink();

    // Suggest the next easiest missing step
    final String nextTip;
    final String nextRoute;
    if (!profile.hasPhoto) {
      nextTip = 'Add a profile photo (+20%)';
      nextRoute = '/profile/edit';
    } else if (profile.bio.trim().isEmpty) {
      nextTip = 'Write a short bio (+20%)';
      nextRoute = '/profile/edit';
    } else if (profile.offeredCount == 0) {
      nextTip = 'Add a skill you can teach (+15%)';
      nextRoute = '/profile/skills';
    } else if (profile.wantedCount == 0) {
      nextTip = 'Add a skill you want to learn (+15%)';
      nextRoute = '/profile/skills';
    } else if (profile.location.trim().isEmpty) {
      nextTip = 'Add your location (+10%)';
      nextRoute = '/profile/edit';
    } else if (profile.languages.isEmpty) {
      nextTip = 'Add languages you speak (+10%)';
      nextRoute = '/profile/edit';
    } else {
      nextTip = 'Set your session schedule preferences (+10%)';
      nextRoute = '/profile/edit';
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: BentoCard(
        onTap: () => context.push(nextRoute),
        padding: const EdgeInsets.all(14),
        radius: 18,
        accentGlow: AppTheme.primaryColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Profile completion',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                ),
                Text(
                  '$completion%',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: completion / 100,
                minHeight: 6,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppTheme.primaryColor.withValues(alpha: 0.10),
                valueColor:
                    const AlwaysStoppedAnimation<Color>(AppTheme.primaryColor),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.bolt_rounded, size: 14, color: Colors.amber[700]),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    nextTip,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                const Text(
                  'Complete',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: AppTheme.primaryColor,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────── community pillars & cta ──

class _CommunityPillarsSection extends StatelessWidget {
  const _CommunityPillarsSection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? AppTheme.darkSurface.withValues(alpha: 0.90)
              : Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : AppTheme.primaryColor.withValues(alpha: 0.14),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: isDark ? 0.20 : 0.08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome_rounded,
                                size: 12, color: AppTheme.primaryColor),
                            SizedBox(width: 4),
                            Text(
                              'HOW IT WORKS',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Why SkillSwap?',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Direct, fair knowledge exchange without barriers.',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurface
                          .withValues(alpha: isDark ? 0.65 : 0.60),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _PillarItem(
                    icon: Icons.savings_outlined,
                    title: 'No Money Required',
                    description:
                        'Swap skills directly without financial barriers.',
                  ),
                  const SizedBox(height: 12),
                  const _PillarItem(
                    icon: Icons.connect_without_contact_rounded,
                    title: 'Learn from Real People',
                    description:
                        'Get practical knowledge from peers and professionals.',
                  ),
                  const SizedBox(height: 12),
                  const _PillarItem(
                    icon: Icons.groups_2_rounded,
                    title: 'Build Community',
                    description:
                        'Grow trusted connections through helpful exchanges.',
                  ),
                ],
              ),
            ),
            // Seamless Integrated CTA footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF6510B8),
                    Color(0xFF821DD6),
                    Color(0xFFA020F0),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(22)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Swapping Today',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Turn your skills into opportunities.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.primaryColor,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      elevation: 2,
                    ),
                    onPressed: () => context.go('/explore'),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Explore',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.arrow_forward_rounded, size: 13),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillarItem extends StatelessWidget {
  const _PillarItem({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 19, color: AppTheme.primaryColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.3,
                  color: theme.colorScheme.onSurface
                      .withValues(alpha: isDark ? 0.65 : 0.60),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown while the profile stream warms up. A stalled Firestore connection
/// used to render an endless pulsing loader — after 8 seconds this surfaces
/// a visible problem state with a retry instead.
class _HomeBootGate extends ConsumerStatefulWidget {
  const _HomeBootGate();

  @override
  ConsumerState<_HomeBootGate> createState() => _HomeBootGateState();
}

class _HomeBootGateState extends ConsumerState<_HomeBootGate> {
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_timedOut) return const BrandedLoader();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 48,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 12),
          const Text(
            'Still connecting…',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            'Check your internet connection. Your data is safe — '
            'everything syncs once you are back online.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color:
                  Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => ref.invalidate(meProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
