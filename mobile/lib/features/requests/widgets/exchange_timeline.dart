import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/ai/ai_service.dart';
import '../../../services/repository_providers.dart';

/// Vertical timeline of the exchange so far, rendered from the timestamps
/// already stored on the request document.
class ExchangeTimelineCard extends StatelessWidget {
  const ExchangeTimelineCard({super.key, required this.request});

  final ExchangeRequest request;

  @override
  Widget build(BuildContext context) {
    final events = <(String, IconData, DateTime)>[
      if (request.createdAt != null)
        ('Request sent', Icons.send_outlined, request.createdAt!),
      if (request.finalOfferedSkillName?.isNotEmpty ?? false)
        ('Counter-offer agreed', Icons.swap_horiz, request.updatedAt ?? request.createdAt!),
      if (request.sessionConfirmedAt != null)
        ('Session time confirmed', Icons.event_available_outlined,
            request.sessionConfirmedAt!),
      if (request.sessionStartedAt != null &&
          !request.sessionStartedAt!.isBefore(DateTime(2000)))
        ('Session went live', Icons.videocam_outlined, request.sessionStartedAt!),
      if (request.sessionCompletedAt != null)
        ('Exchange completed 🎉', Icons.celebration_outlined,
            request.sessionCompletedAt!),
    ];
    if (events.length < 2) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Timeline',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            for (var i = 0; i < events.length; i++)
              _row(context, i, events.length, events[i]),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int index, int total,
      (String, IconData, DateTime) event) {
    final isLast = index == total - 1;
    final scheme = Theme.of(context).colorScheme;
    final (label, icon, time) = event;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLast
                      ? scheme.primary
                      : scheme.primary.withValues(alpha: 0.12),
                ),
                child: Icon(icon,
                    size: 14,
                    color: isLast ? Colors.white : scheme.primary),
              ),
              if (!isLast)
                Expanded(
                  child: Container(width: 2, color: scheme.primary.withValues(alpha: 0.2)),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Row(
                children: [
                  Expanded(
                      child: Text(label,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isLast ? FontWeight.w800 : FontWeight.w600))),
                  Text(_stamp(time),
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _stamp(DateTime time) {
    final local = time.toLocal();
    return '${local.day}/${local.month} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}

/// AI completion recap: generate from the shared learning log, view, and
/// open the shareable certificate.
class SessionRecapCard extends ConsumerStatefulWidget {
  const SessionRecapCard({super.key, required this.request});

  final ExchangeRequest request;

  @override
  ConsumerState<SessionRecapCard> createState() => _SessionRecapCardState();
}

class _SessionRecapCardState extends ConsumerState<SessionRecapCard> {
  bool _generating = false;

  Future<void> _generate() async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      final notes =
          await ref.read(requestsRepositoryProvider).watchNotes(widget.request.id).first;
      final me = ref.read(meProvider).value;
      final iAmSender = widget.request.senderUid == me?.uid;
      final recap = await ref.read(aiServiceProvider).generateSessionRecap(
            teacherName: iAmSender
                ? me?.name ?? 'The teacher'
                : _otherName(me?.uid),
            learnerName: iAmSender
                ? _otherName(me?.uid)
                : me?.name ?? 'The learner',
            teachSkill: widget.request.effectiveOfferedSkillName,
            learnSkill: widget.request.effectiveRequestedSkillName,
            logEntries: [for (final n in notes) '${n.authorName}: ${n.text}'],
          );
      await ref
          .read(requestsRepositoryProvider)
          .saveSessionRecap(widget.request.id, recap);
      if (mounted) showAppMessage(context, 'Recap ready!');
    } on AiException catch (e) {
      if (mounted) showAppError(context, e);
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  String _otherName(String? myUid) =>
      widget.request.senderUid == myUid
          ? widget.request.receiverName
          : widget.request.senderName;

  @override
  Widget build(BuildContext context) {
    final recap = widget.request.sessionRecap;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_stories, size: 17),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Session recap',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14)),
                ),
                Text('AI generated',
                    style:
                        TextStyle(fontSize: 11, color: Colors.grey.shade500)),
              ],
            ),
            const SizedBox(height: 10),
            if (_generating)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(minHeight: 2),
              )
            else if (recap == null || recap.isEmpty)
              Text(
                'Sum up this exchange: what was taught, what stuck, and what '
                'to learn next — generated from your shared learning log.',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
            if (!_generating && recap != null && recap.isNotEmpty) ...[
              Text(recap,
                  style: const TextStyle(fontSize: 13.5, height: 1.5)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => showSwapCertificate(context, widget.request),
                      icon: const Icon(Icons.card_giftcard, size: 18),
                      label: const Text('Swap certificate'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Regenerate recap',
                    onPressed: _generate,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
            ] else if (!_generating)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _generate,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: const Text('Generate recap'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Branded, shareable "swap certificate" dialog.
Future<void> showSwapCertificate(
    BuildContext context, ExchangeRequest request) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final recap = request.sessionRecap ?? '';
      final shareText = '🎓 SkillSwap certificate\n'
          '${request.senderName} & ${request.receiverName} completed a skill '
          'exchange: ${request.effectiveOfferedSkillName} ↔ '
          '${request.effectiveRequestedSkillName}.\n\n$recap';
      return AlertDialog(
        backgroundColor: Colors.white,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: AppGradients.brand,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  const Icon(Icons.workspace_premium,
                      color: Colors.white, size: 40),
                  const SizedBox(height: 8),
                  const Text('SkillSwap Certificate',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16)),
                  const SizedBox(height: 10),
                  Text('${request.senderName} & ${request.receiverName}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14)),
                  const SizedBox(height: 6),
                  Text(
                    '${request.effectiveOfferedSkillName}  ↔  '
                    '${request.effectiveRequestedSkillName}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.95),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600),
                  ),
                  if (request.sessionCompletedAt != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Completed ${request.sessionCompletedAt!.toLocal().day}/'
                      '${request.sessionCompletedAt!.toLocal().month}/'
                      '${request.sessionCompletedAt!.toLocal().year}',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            if (recap.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(recap,
                  style: const TextStyle(fontSize: 12.5, height: 1.45)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              Share.share(shareText);
            },
            icon: const Icon(Icons.ios_share, size: 18),
            label: const Text('Share'),
          ),
        ],
      );
    },
  );
}
