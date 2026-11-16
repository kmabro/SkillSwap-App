import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../services/repositories/admin_repository.dart';
import '../../../services/repository_providers.dart';

/// Admin → Alerts: quick stats plus prioritized, severity-colored alert
/// cards (web admin panel parity).
class AdminAlertsScreen extends ConsumerWidget {
  const AdminAlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(adminAlertsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Alerts')),
      body: alerts.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(adminAlertsProvider),
        ),
        data: (snapshot) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminAlertsProvider),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              FadeIn(
                child: Row(
                  children: [
                    _QuickStat(
                      icon: Icons.hourglass_top_outlined,
                      label: 'Pending requests',
                      value: snapshot.pendingRequests,
                    ),
                    _QuickStat(
                      icon: Icons.swap_horiz,
                      label: 'Total exchanges',
                      value: snapshot.totalExchanges,
                    ),
                    _QuickStat(
                      icon: Icons.podcasts_outlined,
                      label: 'Active users (15 min)',
                      value: snapshot.activeUsers,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (final (i, alert) in snapshot.alerts.indexed)
                FadeIn(
                  delay: Duration(milliseconds: 40 * i),
                  child: _AlertCard(alert: alert),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickStat extends StatelessWidget {
  const _QuickStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Icon(icon, color: cs.primary),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$value',
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            Text(label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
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
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.16),
            child: Icon(_severityIcon(alert.severity), color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        alert.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        alert.severity.name.toUpperCase(),
                        style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(alert.message),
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
        AdminAlertSeverity.critical => Icons.error_outline,
        AdminAlertSeverity.high => Icons.warning_amber_rounded,
        AdminAlertSeverity.medium => Icons.info_outline,
        AdminAlertSeverity.info => Icons.check_circle_outline,
      };
}
