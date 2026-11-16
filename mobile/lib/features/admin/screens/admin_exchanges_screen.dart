import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/repository_providers.dart';

/// Admin → Exchanges: read-only monitor of every exchange request,
/// newest-updated first, with search and status filtering.
class AdminExchangesScreen extends ConsumerStatefulWidget {
  const AdminExchangesScreen({super.key});

  @override
  ConsumerState<AdminExchangesScreen> createState() =>
      _AdminExchangesScreenState();
}

enum _StatusFilter { all, pending, ongoing, completed, rejected }

class _AdminExchangesScreenState extends ConsumerState<AdminExchangesScreen> {
  final _search = TextEditingController();
  String _query = '';
  _StatusFilter _statusFilter = _StatusFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matchesStatus(ExchangeRequest r) => switch (_statusFilter) {
        _StatusFilter.all => true,
        _StatusFilter.pending =>
          r.status == RequestStatus.pending || r.status == RequestStatus.countered,
        _StatusFilter.ongoing => r.status.isAcceptedLike,
        _StatusFilter.completed => r.status == RequestStatus.completed,
        _StatusFilter.rejected =>
          r.status == RequestStatus.rejected || r.status == RequestStatus.terminated,
      };

  bool _matchesQuery(ExchangeRequest r) {
    if (_query.isEmpty) return true;
    return r.senderName.toLowerCase().contains(_query) ||
        r.receiverName.toLowerCase().contains(_query) ||
        r.effectiveOfferedSkillName.toLowerCase().contains(_query) ||
        r.effectiveRequestedSkillName.toLowerCase().contains(_query);
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(adminAllRequestsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Exchanges')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Search by username or skill',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: SizedBox(
              width: double.infinity,
              child: DropdownButtonFormField<_StatusFilter>(
                initialValue: _statusFilter,
                decoration: const InputDecoration(
                  labelText: 'Status',
                  prefixIcon: Icon(Icons.filter_list),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                      value: _StatusFilter.all, child: Text('All statuses')),
                  DropdownMenuItem(
                      value: _StatusFilter.pending, child: Text('Pending')),
                  DropdownMenuItem(
                      value: _StatusFilter.ongoing, child: Text('Ongoing')),
                  DropdownMenuItem(
                      value: _StatusFilter.completed,
                      child: Text('Completed')),
                  DropdownMenuItem(
                      value: _StatusFilter.rejected, child: Text('Rejected')),
                ],
                onChanged: (v) =>
                    setState(() => _statusFilter = v ?? _StatusFilter.all),
              ),
            ),
          ),
          Expanded(
            child: requests.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(adminAllRequestsProvider),
              ),
              data: (list) {
                final filtered = list
                    .where((r) => _matchesStatus(r) && _matchesQuery(r))
                    .toList();
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.swap_horiz,
                    title: 'No exchanges yet',
                    message: 'Every exchange request on the platform will '
                        'appear here, newest activity first.',
                  );
                }
                if (filtered.isEmpty) {
                  return const EmptyState(
                    icon: Icons.search_off,
                    title: 'No exchanges match',
                    message: 'Try a different search term or status filter.',
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.invalidate(adminAllRequestsProvider),
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final r = filtered[i];
                      return FadeIn(
                        delay: Duration(milliseconds: 25 * (i % 8)),
                        child: Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          child: ListTile(
                            leading: Icon(
                              r.status == RequestStatus.completed
                                  ? Icons.done_all_outlined
                                  : r.status.isAcceptedLike
                                      ? Icons.play_circle_outline
                                      : Icons.swap_horiz,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            title: Text(
                              '${r.senderName} → ${r.receiverName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.effectiveOfferedSkillName} ↔ '
                                  '${r.effectiveRequestedSkillName}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  'Updated ${_formatTimestamp(r.updatedAt)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                            isThreeLine: true,
                            trailing: RequestStatusChip(status: r.status),
                          ),
                        ),
                      );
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

  String _formatTimestamp(DateTime? d) => d == null
      ? '—'
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
}
