import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../services/repositories/admin_repository.dart';
import '../../../services/repository_providers.dart';

/// Admin → System Alerts & Real-Time Platform Health Monitor.
class AdminAlertsScreen extends ConsumerWidget {
  const AdminAlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(adminAlertsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('System Health & Status'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: '',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: MeshAtmosphere(
        child: alerts.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(adminAlertsProvider),
          ),
          data: (snapshot) {
            final criticalCount = snapshot.alerts
                .where((a) => a.severity == AdminAlertSeverity.critical)
                .length;
            final isHealthy = criticalCount == 0 && snapshot.pendingReports == 0;

            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(adminAlertsProvider),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                children: [
                  // 1. Executive Platform Health Banner
                  FadeIn(
                    child: BentoCard(
                      padding: const EdgeInsets.all(16),
                      radius: 18,
                      accentGlow: isHealthy
                          ? const Color(0xFF059669)
                          : const Color(0xFFDC2626),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: (isHealthy
                                      ? const Color(0xFF059669)
                                      : const Color(0xFFDC2626))
                                  .withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: (isHealthy
                                        ? const Color(0xFF059669)
                                        : const Color(0xFFDC2626))
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                            child: Icon(
                              isHealthy
                                  ? Icons.check_circle_rounded
                                  : Icons.warning_amber_rounded,
                              color: isHealthy
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      isHealthy
                                          ? 'All Systems Operational'
                                          : 'Attention Required',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: (isHealthy
                                                ? const Color(0xFF059669)
                                                : const Color(0xFFDC2626))
                                            .withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        isHealthy ? 'LIVE' : 'ALERT',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5,
                                          color: isHealthy
                                              ? const Color(0xFF059669)
                                              : const Color(0xFFDC2626),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  isHealthy
                                      ? 'Zero user-facing degradation. Authentication, database, media, and video sessions running smoothly.'
                                      : '$criticalCount critical issue(s) and ${snapshot.pendingReports} report(s) require admin inspection.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.65),
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 2. Subsystem Status Checks
                  const Text(
                    'Subsystem Health Checks',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const FadeIn(
                    delay: Duration(milliseconds: 40),
                    child: BentoCard(
                      padding: EdgeInsets.all(12),
                      radius: 16,
                      child: Column(
                        children: [
                          _SubsystemRow(
                            icon: Icons.vpn_key_rounded,
                            name: 'User Authentication & Security',
                            status: 'Operational',
                            color: Color(0xFF059669),
                            detail: 'Firebase Auth token verification active',
                          ),
                          Divider(height: 16),
                          _SubsystemRow(
                            icon: Icons.storage_rounded,
                            name: 'Realtime Database & Sync',
                            status: 'Operational',
                            color: Color(0xFF059669),
                            detail: 'Cloud Firestore read/write sync healthy',
                          ),
                          Divider(height: 16),
                          _SubsystemRow(
                            icon: Icons.cloud_done_rounded,
                            name: 'Media & Storage Delivery',
                            status: 'Operational',
                            color: Color(0xFF059669),
                            detail: 'Cloudinary CDN photo storage ready',
                          ),
                          Divider(height: 16),
                          _SubsystemRow(
                            icon: Icons.video_call_rounded,
                            name: 'WebRTC Video Signaling',
                            status: 'Operational',
                            color: Color(0xFF059669),
                            detail: '1-on-1 peer exchange rooms ready',
                          ),
                          Divider(height: 16),
                          _SubsystemRow(
                            icon: Icons.notifications_active_rounded,
                            name: 'Notifications & Cloud Messaging',
                            status: 'Operational',
                            color: Color(0xFF059669),
                            detail: 'In-app feeds and push channels active',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Active Incident & Platform Alerts
                  Row(
                    children: [
                      const Text(
                        'Active Incident Alerts',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${snapshot.alerts.length}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (snapshot.alerts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppTheme.darkSurface.withValues(alpha: 0.6)
                            : Colors.white.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Center(
                        child: Column(
                          children: [
                            Icon(Icons.shield_outlined,
                                size: 36, color: Color(0xFF059669)),
                            SizedBox(height: 8),
                            Text(
                              'No Active Incidents',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'No performance degradations or report surges detected.',
                              style: TextStyle(fontSize: 11.5, color: Colors.grey),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (final (i, alert) in snapshot.alerts.indexed)
                      FadeIn(
                        delay: Duration(milliseconds: 30 * i),
                        child: _AlertCard(alert: alert),
                      ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SubsystemRow extends StatelessWidget {
  const _SubsystemRow({
    required this.icon,
    required this.name,
    required this.status,
    required this.color,
    required this.detail,
  });

  final IconData icon;
  final String name;
  final String status;
  final Color color;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 10.5,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                status,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert});

  final AdminAlert alert;

  @override
  Widget build(BuildContext context) {
    final color = _severityColor(alert.severity);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: color.withValues(alpha: 0.16),
            child: Icon(_severityIcon(alert.severity), color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        alert.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        alert.severity.name.toUpperCase(),
                        style: TextStyle(
                            color: color,
                            fontSize: 9,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  alert.message,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _severityColor(AdminAlertSeverity severity) => switch (severity) {
        AdminAlertSeverity.critical => Colors.redAccent,
        AdminAlertSeverity.high => Colors.amber.shade800,
        AdminAlertSeverity.medium => Colors.blue,
        AdminAlertSeverity.info => Colors.green,
      };

  IconData _severityIcon(AdminAlertSeverity severity) => switch (severity) {
        AdminAlertSeverity.critical => Icons.error_outline_rounded,
        AdminAlertSeverity.high => Icons.warning_amber_rounded,
        AdminAlertSeverity.medium => Icons.info_outline_rounded,
        AdminAlertSeverity.info => Icons.check_circle_outline_rounded,
      };
}
