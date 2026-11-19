import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/app_notification.dart'
    show Review;
import '../../../domain/models/exchange_request.dart';
import '../../../services/repository_providers.dart';

/// Latest reviews received by [uid] — home dashboard preview
/// (web dashboard "Recent Feedback" parity).
final myDashboardReviewsProvider =
    StreamProvider.autoDispose.family<List<Review>, String>((ref, uid) {
  return ref.watch(reviewsRepositoryProvider).watchReviewsForUser(uid, limit: 3);
});

class _DayTally {
  _DayTally(this.label);
  final String label;
  int requests = 0;
  int completed = 0;
  int rejected = 0;
}

/// Weekly summary: request/completed/rejected counts for the last 7 days,
/// a per-day trend chart, and the most-used skill (web dashboard parity).
class WeeklySummaryCard extends StatelessWidget {
  const WeeklySummaryCard({
    super.key,
    required this.requests,
    required this.myUid,
  });

  final List<ExchangeRequest> requests;
  final String myUid;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = List.generate(7, (i) {
      final d = today.subtract(Duration(days: 6 - i));
      return _DayTally(DateFormat.E().format(d));
    });

    // Maps a timestamp to the trend column index (0 = six days ago,
    // 6 = today) or -1 when outside the window.
    int dayIndex(DateTime? dt) {
      if (dt == null) return -1;
      final daysAgo = today.difference(DateTime(dt.year, dt.month, dt.day)).inDays;
      if (daysAgo < 0 || daysAgo > 6) return -1;
      return 6 - daysAgo;
    }

    final skillCount = <String, int>{};
    for (final r in requests) {
      final createdIdx = dayIndex(r.createdAt);
      if (createdIdx >= 0) days[createdIdx].requests += 1;

      final updatedIdx = dayIndex(r.updatedAt);
      switch (r.status) {
        case RequestStatus.completed:
          if (updatedIdx >= 0) days[updatedIdx].completed += 1;
        case RequestStatus.rejected:
        case RequestStatus.terminated:
          if (updatedIdx >= 0) days[updatedIdx].rejected += 1;
        default:
          break;
      }
      final offered = r.finalOfferedSkillName ?? r.offeredSkillName;
      final requested = r.finalRequestedSkillName ?? r.requestedSkillName;
      if (r.senderUid == myUid && offered.isNotEmpty) {
        skillCount[offered] = (skillCount[offered] ?? 0) + 1;
      }
      if (r.receiverUid == myUid && requested.isNotEmpty) {
        skillCount[requested] = (skillCount[requested] ?? 0) + 1;
      }
    }

    final totalRequests = days.fold<int>(0, (s, d) => s + d.requests);
    final totalCompleted = days.fold<int>(0, (s, d) => s + d.completed);
    final totalRejected = days.fold<int>(0, (s, d) => s + d.rejected);
    final topSkill = skillCount.entries.isEmpty
        ? null
        : skillCount.entries.reduce((a, b) => a.value >= b.value ? a : b).key;

    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final hasActivity =
        totalRequests + totalCompleted + totalRejected > 0;
    if (!hasActivity) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: AppSpacing.page,
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        radius: 22,
        accentGlow: AppTheme.primaryColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const ThreeDIconPlate(
                      icon: Icons.insights_rounded,
                      size: 28,
                      primaryColor: AppTheme.primaryColor,
                      secondaryColor: AppTheme.secondaryColor,
                      elevation: 2,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'This week',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                if (topSkill != null)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: scheme.secondary.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Text(
                        'Top: $topSkill',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSecondaryContainer,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (!hasActivity)
              // Intentionally designed modern empty state
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: scheme.primary.withValues(alpha: 0.12)),
                ),
                child: Row(
                  children: [
                    const ThreeDIconPlate(
                      icon: Icons.calendar_month_rounded,
                      primaryColor: AppTheme.primaryColor,
                      secondaryColor: AppTheme.secondaryColor,
                      size: 42,
                      elevation: 3,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ready for new skills?',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              )),
                          const SizedBox(height: 2),
                          Text(
                            'Exchange skills with peers this week and track your progress right here.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              Row(
                children: [
                  _WeeklyStat(
                      value: totalRequests,
                      label: 'Requests',
                      color: scheme.primary),
                  const SizedBox(width: 10),
                  _WeeklyStat(
                      value: totalCompleted,
                      label: 'Completed',
                      color: AppTheme.successColor),
                  const SizedBox(width: 10),
                  _WeeklyStat(
                      value: totalRejected,
                      label: 'Rejected',
                      color: AppTheme.dangerColor),
                ],
              ),
              const SizedBox(height: 14),
              _TrendBars(days: days),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _LegendDot(color: scheme.primary, label: 'Requests'),
                  const SizedBox(width: 14),
                  const _LegendDot(
                      color: AppTheme.successColor, label: 'Completed'),
                  const SizedBox(width: 14),
                  const _LegendDot(
                      color: AppTheme.dangerColor, label: 'Rejected'),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeeklyStat extends StatelessWidget {
  const _WeeklyStat(
      {required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: color.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          children: [
            Text('$value',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: color)),
            const SizedBox(height: 2),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendBars extends StatelessWidget {
  const _TrendBars({required this.days});

  final List<_DayTally> days;

  @override
  Widget build(BuildContext context) {
    final max = days
        .fold<int>(0,
            (m, d) => [m, d.requests, d.completed, d.rejected].reduce((a, b) => a > b ? a : b))
        .clamp(1, 999);
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 82,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++) ...[
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _bar(days[i].requests, max, scheme.primary),
                      const SizedBox(width: 2.5),
                      _bar(days[i].completed, max, AppTheme.successColor),
                      const SizedBox(width: 2.5),
                      _bar(days[i].rejected, max, AppTheme.dangerColor),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(days[i].label,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(
                              fontSize: 10.5,
                              fontWeight: i == days.length - 1
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: i == days.length - 1
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.55))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bar(int value, int max, Color color) {
    final h = value == 0 ? 3.5 : 10.0 + 44.0 * (value / max);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: h),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, height, _) => Container(
        width: 8,
        height: height,
        decoration: BoxDecoration(
          gradient: value == 0
              ? null
              : LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    color.withValues(alpha: 0.7),
                    color,
                  ],
                ),
          color: value == 0 ? color.withValues(alpha: 0.18) : null,
          borderRadius: BorderRadius.circular(4),
          boxShadow: value > 0
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// Latest feedback received (web dashboard "Recent Feedback" parity).
class RecentFeedbackCard extends ConsumerWidget {
  const RecentFeedbackCard({super.key, required this.myUid});

  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(myDashboardReviewsProvider(myUid));
    return reviews.when(
      loading: () => const SizedBox.shrink(),
      error: (e, _) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          // Section spacing travels with the card so an empty section
          // (loading/empty states render shrink) leaves no gap behind.
          padding: const EdgeInsets.only(top: 16),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Recent feedback',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final r in list) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(r.fromUserName?.isNotEmpty == true
                          ? r.fromUserName!
                          : 'A SkillSwap member'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${'★' * r.rating}${'☆' * (5 - r.rating)}',
                            style: const TextStyle(
                                color: AppTheme.warningColor),
                          ),
                          if (r.feedback.isNotEmpty)
                            Text(
                              r.feedback,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (r != list.last) const Divider(height: 1),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Recent exchange activity feed (web dashboard "Recent Activity" parity).
class RecentActivityCard extends StatelessWidget {
  const RecentActivityCard({
    super.key,
    required this.requests,
    required this.myUid,
    required this.onOpen,
  });

  final List<ExchangeRequest> requests;
  final String myUid;
  final void Function(ExchangeRequest request) onOpen;

  @override
  Widget build(BuildContext context) {
    final recent = [...requests]
      ..sort((a, b) =>
          (b.updatedAt ?? b.createdAt ?? DateTime(2000))
              .compareTo(a.updatedAt ?? a.createdAt ?? DateTime(2000)));
    final items = recent.take(5).toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      // Section spacing travels with the card so an empty section leaves
      // no gap behind.
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Recent activity',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final r in items)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onTap: () => onOpen(r),
                  leading: const Icon(Icons.swap_horiz),
                  title: Text(
                    r.senderUid == myUid
                        ? 'You → ${r.receiverName}'
                        : '${r.senderName} → You',
                  ),
                  subtitle: Text(
                    '${r.finalOfferedSkillName ?? r.offeredSkillName} ⇄ '
                    '${r.finalRequestedSkillName ?? r.requestedSkillName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      RequestStatusChip(status: r.status),
                      if (r.updatedAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('d MMM').format(r.updatedAt!),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
