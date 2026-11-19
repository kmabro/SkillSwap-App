import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/controllers/auth_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../services/repository_providers.dart';
import '../widgets/admin_gate.dart';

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
        title: const Row(
          children: [
            ThreeDIconPlate(
              icon: Icons.admin_panel_settings_rounded,
              size: 28,
              primaryColor: AppTheme.primaryColor,
              secondaryColor: AppTheme.secondaryColor,
              elevation: 2,
            ),
            SizedBox(width: 10),
            Text('Admin Command Center'),
          ],
        ),
        actions: [
          const AdminLockButton(),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go('/welcome');
            },
          ),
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
                child: GridView.count(
                  crossAxisCount:
                      MediaQuery.of(context).size.width > 420 ? 3 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.30,
                  children: [
                    _Stat(
                      icon: Icons.people_alt_rounded,
                      label: 'Total Users',
                      value: s.totalUsers,
                      primary: const Color(0xFF7515D5),
                      secondary: const Color(0xFFA020F0),
                    ),
                    _Stat(
                      icon: Icons.block_rounded,
                      label: 'Blocked',
                      value: s.blockedUsers,
                      primary: AppTheme.dangerColor,
                      secondary: const Color(0xFFFF8A70),
                    ),
                    _Stat(
                      icon: Icons.hourglass_top_rounded,
                      label: 'Pending Req.',
                      value: s.pendingRequests,
                      primary: const Color(0xFFA020F0),
                      secondary: const Color(0xFFC9A0F5),
                    ),
                    _Stat(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Active Exch.',
                      value: s.activeExchanges,
                      primary: AppTheme.infoColor,
                      secondary: const Color(0xFF5ED5A8),
                    ),
                    _Stat(
                      icon: Icons.done_all_rounded,
                      label: 'Completed',
                      value: s.completedExchanges,
                      primary: AppTheme.successColor,
                      secondary: const Color(0xFF5BD48B),
                    ),
                    _Stat(
                      icon: Icons.flag_rounded,
                      label: 'Pending Reports',
                      value: s.pendingReports,
                      primary: AppTheme.warningColor,
                      secondary: const Color(0xFFFF8A70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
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
                ('/admin/reports', Icons.flag_rounded, 'Reports queue',
                    'Review, warn, block or resolve user reports', AppTheme.warningColor),
                ('/admin/users', Icons.manage_accounts_rounded, 'Users',
                    'Block/unblock accounts, promote or demote admins', AppTheme.primaryColor),
                ('/admin/skills', Icons.school_rounded, 'Skills',
                    'Restrict or restore skills across the platform', AppTheme.secondaryColor),
                ('/admin/sessions', Icons.videocam_rounded, 'Live sessions',
                    'Monitor active exchange sessions and force-end them', AppTheme.infoColor),
                ('/admin/exchanges', Icons.swap_horizontal_circle_rounded,
                    'Exchanges', 'Monitor every exchange request and status', AppTheme.primaryColor),
                ('/admin/analytics', Icons.insights_rounded, 'Analytics',
                    'KPIs, trends and charts across the platform', AppTheme.secondaryColor),
                ('/admin/activity-logs', Icons.receipt_long_rounded,
                    'Activity logs',
                    'Registrations, requests, reports and feedback feed', AppTheme.infoColor),
                ('/admin/audit', Icons.policy_rounded, 'Audit trail',
                    'Every moderation action: admin, target and time', AppTheme.primaryColor),
                ('/admin/alerts', Icons.notifications_active_rounded,
                    'Alerts', 'Prioritized warnings and health signals', AppTheme.dangerColor),
                ('/admin/feedback', Icons.reviews_rounded, 'Feedback',
                    'Browse and moderate submitted exchange reviews', AppTheme.warningColor),
                ('/admin/settings', Icons.tune_rounded, 'Platform settings',
                    'Toggle registrations, reports, sessions, ratings', AppTheme.primaryColor),
                ('/admin/announcements', Icons.campaign_rounded, 'Broadcast announcement',
                    'Send platform updates, maintenance, or notices to all users', AppTheme.primaryColor),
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
                              ThreeDIconPlate(
                                icon: e.value.$2,
                                size: 36,
                                primaryColor: e.value.$5,
                                secondaryColor: Color.lerp(e.value.$5, Colors.white, 0.25)!,
                                elevation: 3,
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
    required this.secondary,
  });

  final IconData icon;
  final String label;
  final int value;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.all(12),
      radius: 18,
      accentGlow: primary,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ThreeDIconPlate(
            icon: icon,
            size: 32,
            primaryColor: primary,
            secondaryColor: secondary,
            elevation: 3,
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
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
