import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/controllers/auth_controller.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../services/repository_providers.dart';

/// Admin Command Center: live 2026 Bento metrics + modern moderation tools.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider).value;
    final stats = ref.watch(adminStatsProvider);

    if (me != null && me.role != 'admin' && me.role != 'super_admin') {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin')),
        body: const EmptyState(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Admins only',
          message:
              'Your account does not have administrator access. '
              'See mobile/README.md §Admin for how to grant it.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: const Icon(Icons.shield_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Text(
              'SkillSwap Admin',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Log out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go('/welcome');
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: stats.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(adminStatsProvider),
        ),
        data: (s) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminStatsProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              FadeIn(
                child: GridView(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount:
                        MediaQuery.of(context).size.width > 420 ? 3 : 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: 114,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _Stat(
                      icon: Icons.people_alt_rounded,
                      label: 'Total Users',
                      value: s.totalUsers,
                      primary: const Color(0xFF7C3AED),
                    ),
                    _Stat(
                      icon: Icons.sensors_rounded,
                      label: 'Online Now',
                      value: s.onlineUsers,
                      primary: const Color(0xFF059669),
                    ),
                    _Stat(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Active Swaps',
                      value: s.activeExchanges,
                      primary: const Color(0xFF0D9488),
                    ),
                    _Stat(
                      icon: Icons.check_circle_rounded,
                      label: 'Completed Swaps',
                      value: s.completedExchanges,
                      primary: const Color(0xFF2563EB),
                    ),
                    _Stat(
                      icon: Icons.school_rounded,
                      label: 'Total Skills',
                      value: s.totalSkills,
                      primary: const Color(0xFF4F46E5),
                    ),
                    _Stat(
                      icon: Icons.flag_rounded,
                      label: 'Pending Reports',
                      value: s.pendingReports,
                      primary: const Color(0xFFEA580C),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Moderation & Platform Tools',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 10),
              ...[
                (
                  '/admin/users',
                  Icons.people_alt_rounded,
                  'Users & Accounts',
                  'Search users, block/unblock accounts, promote admins',
                  const Color(0xFF7C3AED),
                ),
                (
                  '/admin/skills',
                  Icons.school_rounded,
                  'Skills Moderation',
                  'Review catalog, restrict or remove platform skills',
                  const Color(0xFF2563EB),
                ),
                (
                  '/admin/exchanges',
                  Icons.swap_horizontal_circle_rounded,
                  'Exchanges Oversight',
                  'Monitor peer swaps, request stages, and statuses',
                  const Color(0xFF0D9488),
                ),
                (
                  '/admin/sessions',
                  Icons.videocam_rounded,
                  'Live Video Sessions',
                  'Inspect active exchange sessions and force-end if needed',
                  const Color(0xFF0284C7),
                ),
                (
                  '/admin/reports',
                  Icons.flag_rounded,
                  'Reports Queue',
                  'Investigate user flags, issue warnings, resolve disputes',
                  const Color(0xFFEA580C),
                ),
                (
                  '/admin/announcements',
                  Icons.campaign_rounded,
                  'Broadcast Announcement',
                  'Send platform updates, maintenance, or notices to all users',
                  const Color(0xFF9333EA),
                ),
                (
                  '/admin/analytics',
                  Icons.insights_rounded,
                  'Platform Analytics',
                  'Growth charts, user activity KPIs, and retention trends',
                  const Color(0xFF4F46E5),
                ),
                (
                  '/admin/activity-logs',
                  Icons.receipt_long_rounded,
                  'Activity Logs',
                  'Live feed of registrations, requests, reports, and reviews',
                  const Color(0xFF059669),
                ),
                (
                  '/admin/audit',
                  Icons.policy_rounded,
                  'Admin Audit Trail',
                  'Every moderation action: admin actor, target, and timestamp',
                  const Color(0xFF6366F1),
                ),
                (
                  '/admin/alerts',
                  Icons.notifications_active_rounded,
                  'System Alerts',
                  'Prioritized health warnings and moderation signals',
                  const Color(0xFFDC2626),
                ),
                (
                  '/admin/feedback',
                  Icons.reviews_rounded,
                  'Reviews & Feedback',
                  'Moderate submitted session ratings and written reviews',
                  const Color(0xFFD97706),
                ),
                (
                  '/admin/settings',
                  Icons.tune_rounded,
                  'Platform Settings',
                  'Toggle registrations, reports, live sessions, and ratings',
                  const Color(0xFF475569),
                ),
              ].asMap().entries.map(
                    (e) => FadeIn(
                      delay: Duration(milliseconds: 30 * e.key),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: BentoCard(
                          onTap: () => context.push(e.value.$1),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          radius: 18,
                          accentGlow: e.value.$5,
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: e.value.$5.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: e.value.$5.withValues(alpha: 0.25),
                                    width: 1,
                                  ),
                                ),
                                child: Icon(e.value.$2, size: 22, color: e.value.$5),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      e.value.$3,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      e.value.$4,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.4),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    required this.primary,
  });

  final IconData icon;
  final String label;
  final int value;
  final Color primary;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      radius: 16,
      accentGlow: primary,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: primary.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Icon(icon, size: 18, color: primary),
          ),
          const SizedBox(height: 6),
          CountUpNumber(
            value: value.toDouble(),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.65),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
