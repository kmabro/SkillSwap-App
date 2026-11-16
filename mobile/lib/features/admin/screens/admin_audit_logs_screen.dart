import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/models/admin_audit_log.dart';
import '../../../services/repository_providers.dart';

/// Admin → Audit trail.
///
/// Every moderation write (block, promote, report action, skill delete, forced
/// session end, setting change, review delete) is appended to
/// `adminActivityLogs` and rendered here as a timeline. The collection is
/// append-only by security rule, so this is the "who did what, when" record.
class AdminAuditLogsScreen extends ConsumerWidget {
  const AdminAuditLogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(adminAuditLogsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Audit trail')),
      body: logs.when(
        loading: () => const SkeletonList(itemCount: 8),
        error: (e, _) => ErrorView(error: e),
        data: (entries) {
          if (entries.isEmpty) {
            return const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No admin actions yet',
              message: 'Moderation actions taken from the admin area appear '
                  'here with the admin, the target and the time.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount: entries.length,
            itemBuilder: (context, i) => FadeIn(
              delay: Duration(milliseconds: 30 * (i % 8)),
              child: _AuditTile(
                log: entries[i],
                isLast: i == entries.length - 1,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.log, required this.isLast});

  final AdminAuditLog log;
  final bool isLast;

  static const _meta = <String, (IconData, Color)>{
    'user': (Icons.person_outline, Color(0xFF7B16D1)),
    'report': (Icons.flag_outlined, Color(0xFFE4572E)),
    'skill': (Icons.school_outlined, Color(0xFF2E86AB)),
    'exchange': (Icons.swap_horiz, Color(0xFF2E9E5B)),
    'review': (Icons.star_outline, Color(0xFFF59E0B)),
    'setting': (Icons.tune, Color(0xFF6B7280)),
    'push': (Icons.campaign_outlined, Color(0xFFC42BEA)),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, tint) =
        _meta[log.area] ?? (Icons.shield_outlined, AppTheme.primaryColor);
    final when = log.createdAt?.toLocal();

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Timeline rail.
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(color: tint.withValues(alpha: 0.25)),
                  ),
                  child: Icon(icon, size: 15, color: tint),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: Colors.black.withValues(alpha: 0.07),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Container(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border:
                      Border.all(color: Colors.black.withValues(alpha: 0.06)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.summary.isEmpty ? log.action : log.summary,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: tint.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            log.action,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                              color: tint,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            [
                              log.actorName,
                              if (when != null)
                                DateFormat('d MMM · HH:mm').format(when),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
