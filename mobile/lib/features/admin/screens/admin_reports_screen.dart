import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/enums.dart';
import '../../../services/repository_providers.dart';

/// Admin → Reports queue: the web app's review/warn/resolve/block/unblock
/// state machine, one card per report.
class AdminReportsScreen extends ConsumerWidget {
  const AdminReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(adminReportsProvider);
    final repo = ref.watch(adminRepositoryProvider);

    Future<void> act(String id, String action) async {
      try {
        await repo.reportAction(id, action);
        ref.invalidate(adminReportsProvider);
        ref.invalidate(adminStatsProvider);
        if (context.mounted) showAppMessage(context, 'Done.');
      } catch (e) {
        if (context.mounted) showAppError(context, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: reports.when(
        loading: () => const LoadingView(),
        error: (e, _) =>
            ErrorView(error: e, onRetry: () => ref.invalidate(adminReportsProvider)),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.flag_outlined,
              title: 'No reports',
              message: 'User reports will appear here for moderation.',
            );
          }
          return ListView(
            children: [
              for (final (i, report) in list.indexed)
                FadeIn(
                  delay: Duration(milliseconds: 30 * (i % 8)),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _statusChip(report.status),
                              const Spacer(),
                              Text(
                                _shortDate(report.createdAt),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${report.reporterName ?? 'User'} reported '
                            '${report.targetName ?? 'user'} — ${report.reason.label}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (report.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(report.description),
                          ],
                          if (report.attachments.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final (i, url)
                                      in report.attachments.indexed)
                                    ActionChip(
                                      avatar: const Icon(Icons.attach_file,
                                          size: 16),
                                      label: Text('Proof ${i + 1}'),
                                      onPressed: () async {
                                        final uri = Uri.tryParse(url);
                                        if (uri == null ||
                                            !await launchUrl(uri,
                                                mode: LaunchMode
                                                    .externalApplication)) {
                                          if (context.mounted) {
                                            showAppMessage(context,
                                                'Could not open attachment.');
                                          }
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              if (report.status == ReportStatus.pending) ...[
                                FilledButton.tonal(
                                  onPressed: () => act(report.id, 'review'),
                                  child: const Text('Review'),
                                ),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: Colors.red.shade100,
                                      foregroundColor: Colors.red.shade800),
                                  onPressed: () => act(report.id, 'block'),
                                  child: const Text('Block user'),
                                ),
                              ],
                              if (report.status == ReportStatus.reviewing) ...[
                                FilledButton.tonal(
                                  onPressed: () => act(report.id, 'resolve'),
                                  child: const Text('Resolve'),
                                ),
                                OutlinedButton(
                                  onPressed: () => act(report.id, 'warn'),
                                  child: const Text('Warn'),
                                ),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                      backgroundColor: Colors.red.shade100,
                                      foregroundColor: Colors.red.shade800),
                                  onPressed: () => act(report.id, 'block'),
                                  child: const Text('Block user'),
                                ),
                              ],
                              if (report.status == ReportStatus.blocked)
                                OutlinedButton(
                                  onPressed: () => act(report.id, 'unblock'),
                                  child: const Text('Unblock user'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  String _shortDate(DateTime? d) =>
      d == null ? '' : '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  Widget _statusChip(ReportStatus status) {
    final color = switch (status) {
      ReportStatus.pending => Colors.amber.shade800,
      ReportStatus.reviewing => Colors.blue,
      ReportStatus.warned => Colors.orange,
      ReportStatus.resolved => Colors.green,
      ReportStatus.blocked => Colors.redAccent,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(status.value.toUpperCase(),
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}
