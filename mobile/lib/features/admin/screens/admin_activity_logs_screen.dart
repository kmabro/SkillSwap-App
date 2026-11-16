import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../services/repositories/admin_repository.dart';
import '../../../services/repository_providers.dart';

/// Admin → Activity logs: the web panel's merged feed of registrations,
/// request updates, reports and feedback, with type/severity filters and
/// client-side pagination.
class AdminActivityLogsScreen extends ConsumerStatefulWidget {
  const AdminActivityLogsScreen({super.key});

  @override
  ConsumerState<AdminActivityLogsScreen> createState() =>
      _AdminActivityLogsScreenState();
}

class _AdminActivityLogsScreenState
    extends ConsumerState<AdminActivityLogsScreen> {
  static const _pageSize = 25;

  AdminActivityType? _type;
  AdminActivitySeverity? _severity;
  int _shown = _pageSize;

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(adminActivityFeedProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Activity logs')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<AdminActivityType?>(
                    initialValue: _type,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Event type',
                      prefixIcon: Icon(Icons.filter_list),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('All types')),
                      DropdownMenuItem(
                          value: AdminActivityType.registration,
                          child: Text('Registrations')),
                      DropdownMenuItem(
                          value: AdminActivityType.request,
                          child: Text('Requests')),
                      DropdownMenuItem(
                          value: AdminActivityType.report,
                          child: Text('Reports')),
                      DropdownMenuItem(
                          value: AdminActivityType.feedback,
                          child: Text('Feedback')),
                    ],
                    onChanged: (v) => setState(() {
                      _type = v;
                      _resetPage();
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<AdminActivitySeverity?>(
                    initialValue: _severity,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Severity',
                      prefixIcon: Icon(Icons.bolt),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: null, child: Text('All severities')),
                      DropdownMenuItem(
                          value: AdminActivitySeverity.info,
                          child: Text('Info')),
                      DropdownMenuItem(
                          value: AdminActivitySeverity.success,
                          child: Text('Success')),
                      DropdownMenuItem(
                          value: AdminActivitySeverity.warning,
                          child: Text('Warning')),
                      DropdownMenuItem(
                          value: AdminActivitySeverity.error,
                          child: Text('Error')),
                    ],
                    onChanged: (v) => setState(() {
                      _severity = v;
                      _resetPage();
                    }),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: feed.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(adminActivityFeedProvider),
              ),
              data: (f) {
                final events =
                    f.filtered(type: _type, severity: _severity);
                if (events.isEmpty) {
                  return const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No activity',
                    message:
                        'No events match the selected filters. Registrations, '
                        'request updates, reports and feedback will appear '
                        'here as they happen.',
                  );
                }
                final visible = events.take(_shown).toList(growable: false);
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(adminActivityFeedProvider),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: visible.length + 1,
                    itemBuilder: (context, i) {
                      if (i == visible.length) {
                        // Footer: "Load more" or the exhausted marker.
                        if (_shown >= events.length) {
                          return Padding(
                            padding: const EdgeInsets.all(14),
                            child: Center(
                              child: Text(
                                '${events.length} event(s)',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: OutlinedButton(
                            onPressed: () =>
                                setState(() => _shown += _pageSize),
                            child: Text(
                                'Load more (${events.length - _shown} left)'),
                          ),
                        );
                      }
                      return _eventCard(context, visible[i], i);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _resetPage() => _shown = _pageSize;

  Widget _eventCard(BuildContext context, AdminActivityEvent event, int index) {
    final color = _severityColor(event.severity);
    return FadeIn(
      delay: Duration(milliseconds: 25 * (index % 8)),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.14),
                child: Icon(_typeIcon(event.type), size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(event.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 8),
                        Text(_formatTimestamp(event.timestamp),
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                    if (event.actor.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(event.actor,
                          style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600)),
                    ],
                    if (event.details.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(event.details,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  event.severity.name.toUpperCase(),
                  style: TextStyle(
                      color: color, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _severityColor(AdminActivitySeverity severity) => switch (severity) {
        AdminActivitySeverity.info => Colors.blue,
        AdminActivitySeverity.success => Colors.green,
        AdminActivitySeverity.warning => Colors.amber.shade800,
        AdminActivitySeverity.error => Colors.redAccent,
      };

  IconData _typeIcon(AdminActivityType type) => switch (type) {
        AdminActivityType.registration => Icons.person_add_alt_outlined,
        AdminActivityType.request => Icons.swap_horiz,
        AdminActivityType.report => Icons.flag_outlined,
        AdminActivityType.feedback => Icons.star_outline,
      };

  String _formatTimestamp(DateTime? d) {
    if (d == null) return '';
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')} $hh:$mm';
  }
}
