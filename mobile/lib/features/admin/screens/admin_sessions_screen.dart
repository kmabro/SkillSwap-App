import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';

/// Completed/terminated exchange sessions (admin session history).
final _sessionHistoryProvider =
    StreamProvider.autoDispose<List<ExchangeRequest>>((ref) {
  final db = ref.watch(firebaseBootstrapProvider).firestore;
  return db
      .collection('exchangeRequests')
      .where('status', whereIn: ['completed', 'terminated'])
      .orderBy('updatedAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => ExchangeRequest.fromFirestore(d.id, d.data()))
          .toList());
});

/// Admin → Session monitor: live exchange sessions (participants, join/copy
/// link, force-end) plus the history of completed/terminated sessions
/// (web admin session monitor parity).
class AdminSessionsScreen extends ConsumerWidget {
  const AdminSessionsScreen({super.key});

  int _activeParticipants(ExchangeRequest s) {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 3));
    var count = 0;
    if (s.senderLastPingAt?.isAfter(cutoff) ?? false) count++;
    if (s.receiverLastPingAt?.isAfter(cutoff) ?? false) count++;
    return count;
  }

  Future<void> _join(BuildContext context, ExchangeRequest s) async {
    final link = s.sessionLink ?? '';
    if (link.isEmpty) {
      showAppMessage(context, 'This session has no meeting link.');
      return;
    }
    final uri = Uri.tryParse(link);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      await Clipboard.setData(ClipboardData(text: link));
      if (context.mounted) {
        showAppMessage(context, 'Could not open — link copied instead.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(adminSessionsProvider);
    final history = ref.watch(_sessionHistoryProvider);
    final repo = ref.watch(adminRepositoryProvider);

    Future<void> forceEnd(String id) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('End this session?'),
          content: const Text(
              'The exchange will be terminated for both participants and a '
              'system message will be posted to their chat.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('End session')),
          ],
        ),
      );
      if (confirmed != true) return;
      try {
        await repo.forceEndSession(id);
        if (context.mounted) showAppMessage(context, 'Session ended.');
      } catch (e) {
        if (context.mounted) showAppError(context, e);
      }
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Session monitor'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Live'), Tab(text: 'History')],
          ),
        ),
        body: TabBarView(
          children: [
            // ------------------------------------------------------ live
            sessions.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                  error: e, onRetry: () => ref.invalidate(adminSessionsProvider)),
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.videocam_off_outlined,
                    title: 'No active sessions',
                    message: 'Accepted exchanges with live sessions appear here.',
                  );
                }
                return ListView(
                  children: [
                    for (final (i, session) in list.indexed)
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
                                    Icon(
                                      session.sessionStartedAt != null
                                          ? Icons.podcasts
                                          : Icons.pause_circle_outline,
                                      color: session.sessionStartedAt != null
                                          ? Colors.green
                                          : Colors.grey,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${session.senderName} ↔ ${session.receiverName}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.green.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${_activeParticipants(session)}/2 active',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.green),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Teach: ${session.effectiveOfferedSkillName} · '
                                  'Learn: ${session.effectiveRequestedSkillName}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                Text(
                                  session.sessionStartedAt != null
                                      ? 'Live since ${DateFormat('d MMM, HH:mm').format(session.sessionStartedAt!.toLocal())}'
                                      : 'Accepted — session not started yet',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () => _join(context, session),
                                      icon: const Icon(Icons.videocam, size: 18),
                                      label: const Text('Join'),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      onPressed: (session.sessionLink ?? '')
                                              .isEmpty
                                          ? null
                                          : () async {
                                              await Clipboard.setData(
                                                  ClipboardData(
                                                      text:
                                                          session.sessionLink!));
                                              if (context.mounted) {
                                                showAppMessage(
                                                    context, 'Link copied.');
                                              }
                                            },
                                      icon: const Icon(Icons.link, size: 18),
                                      label: const Text('Copy link'),
                                    ),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: () => forceEnd(session.id),
                                      style: TextButton.styleFrom(
                                          foregroundColor: Colors.redAccent),
                                      child: const Text('Force end'),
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
            // --------------------------------------------------- history
            history.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(_sessionHistoryProvider)),
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.history,
                    title: 'No session history yet',
                    message: 'Completed and terminated sessions appear here.',
                  );
                }
                return ListView(
                  children: [
                    for (final s in list)
                      Card(
                        child: ListTile(
                          leading: Icon(
                            s.status == RequestStatus.completed
                                ? Icons.check_circle_outline
                                : Icons.cancel_outlined,
                            color: s.status == RequestStatus.completed
                                ? Colors.green
                                : Colors.grey,
                          ),
                          title: Text(
                              '${s.senderName} ↔ ${s.receiverName}'),
                          subtitle: Text(
                            '${s.effectiveOfferedSkillName} ⇄ ${s.effectiveRequestedSkillName}\n'
                            'Ended ${DateFormat('d MMM, HH:mm').format((s.sessionCompletedAt ?? s.updatedAt ?? DateTime.now()).toLocal())}',
                          ),
                          isThreeLine: true,
                          trailing: RequestStatusChip(status: s.status),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
