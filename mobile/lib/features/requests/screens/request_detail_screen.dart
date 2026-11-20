import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/request_lifecycle.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/ai/ai_service.dart';
import '../../../services/notifications/session_reminders.dart';
import '../../../services/repository_providers.dart';
import '../../matching/controllers/matches_controller.dart'
    show sendExchangeRequest;
import '../../reviews/widgets/review_dialog.dart';
import '../widgets/exchange_extras.dart';
import '../widgets/exchange_timeline.dart';
import 'requests_screen.dart' show CounterOfferSheet;

/// Request detail with the full action set: accept/reject/counter, respond to
/// counter, completion handshake, scheduling, session entry, chat, rating.
class RequestDetailScreen extends ConsumerStatefulWidget {
  const RequestDetailScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<RequestDetailScreen> createState() =>
      _RequestDetailScreenState();
}

class _RequestDetailScreenState extends ConsumerState<RequestDetailScreen> {
  bool _busy = false;
  bool _generatingPlan = false;
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _perform(
    ExchangeRequest request,
    String myUid,
    RequestAction action, {
    String? counterSkillId,
    String? counterSkillName,
  }) async {
    await _run(() async {
      await ref.read(requestsRepositoryProvider).performAction(
            widget.requestId,
            myUid,
            action: action,
            counterSkillId: counterSkillId,
            counterSkillName: counterSkillName,
          );
      if (mounted) showAppMessage(context, 'Done.');
    });
  }

  Future<void> _showCounterSheet(ExchangeRequest request) async {
    final myUid = ref.read(currentUidProvider)!;
    final senderSkills = await ref
        .read(skillsRepositoryProvider)
        .userSkills(request.senderUid);
    final offered = senderSkills
        .where((s) => s.kind == SkillKind.offered)
        .toList();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => CounterOfferSheet(
        request: request,
        offeredSkills: offered,
        onCounterSelected: (skill) {
          _perform(
            request,
            myUid,
            RequestAction.counterOffer,
            counterSkillId: skill.skillId,
            counterSkillName: skill.displayLabel,
          );
        },
      ),
    );
  }

  /// Generate (or regenerate) the AI 4-week learning plan and persist it on
  /// the exchange document.
  Future<void> _generatePlan(ExchangeRequest request) async {
    if (_generatingPlan) return;
    setState(() => _generatingPlan = true);
    try {
      final plan = await ref.read(aiServiceProvider).generateLearningPlan(
            teachSkill: request.effectiveOfferedSkillName,
            learnSkill: request.effectiveRequestedSkillName,
            learnerLevel: 'Intermediate',
            teacherLevel: 'Expert',
          );
      await ref
          .read(requestsRepositoryProvider)
          .saveLearningPlan(request.id, plan);
      if (mounted) showAppMessage(context, 'Learning plan ready!');
    } on AiException catch (e) {
      if (mounted) showAppError(context, e);
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _generatingPlan = false);
    }
  }

  Future<void> _addNote(ExchangeRequest request) async {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null) return;
    final text = _noteController.text.trim();
    if (text.isEmpty) return;
    _noteController.clear();
    try {
      final me = ref.read(meProvider).value;
      await ref.read(requestsRepositoryProvider).addNote(
            request.id,
            myUid,
            me?.name ?? 'Member',
            text,
          );
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  /// One tap to start the next round with the same person and skills.
  Future<void> _exchangeAgain(ExchangeRequest request) async {
    final myUid = ref.read(currentUidProvider)!;
    final iAmSender = request.senderUid == myUid;
    // The original sender teaches the offered skill; from the other side the
    // directions swap so the new request always has me as the sender.
    final teachId = iAmSender
        ? request.effectiveOfferedSkillId
        : request.effectiveRequestedSkillId;
    final teachName = iAmSender
        ? request.effectiveOfferedSkillName
        : request.effectiveRequestedSkillName;
    final learnId = iAmSender
        ? request.effectiveRequestedSkillId
        : request.effectiveOfferedSkillId;
    final learnName = iAmSender
        ? request.effectiveRequestedSkillName
        : request.effectiveOfferedSkillName;

    await _run(() async {
      final error = await sendExchangeRequest(
        ref,
        iAmSender ? request.receiverUid : request.senderUid,
        teachSkillId: teachId,
        teachSkillName: teachName,
        receiveSkillId: learnId,
        receiveSkillName: learnName,
      );
      if (mounted) {
        showAppMessage(context, error ?? 'New exchange request sent!');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider);
    if (myUid == null) return const Scaffold(body: LoadingView());

    // Read from the live streams so the detail reacts to updates.
    final allRequests = [
      ...(ref.watch(activeRequestsProvider).value ?? const []),
      ...(ref.watch(incomingRequestsProvider).value ?? const []),
      ...(ref.watch(outgoingRequestsProvider).value ?? const []),
      ...(ref.watch(completedRequestsProvider).value ?? const []),
    ];
    ExchangeRequest? request;
    for (final r in allRequests) {
      if (r.id == widget.requestId) {
        request = r;
      }
    }
    // Keep the local session reminder in sync with scheduling changes
    // (idempotent: same reminder id per request).
    if (request != null) LocalReminders.syncFor(request);

    if (request == null) {
      // Might be an old/inactive request — try a one-shot fetch.
      return FutureBuilder<ExchangeRequest?>(
        future: ref.read(requestsRepositoryProvider).getRequest(widget.requestId),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(body: LoadingView());
          }
          final r = snap.data;
          if (r == null) {
            return Scaffold(
              appBar: AppBar(),
              body: const EmptyState(
                  icon: Icons.search_off, title: 'Request not found'),
            );
          }
          return _buildBody(context, r, myUid);
        },
      );
    }
    return _buildBody(context, request, myUid);
  }

  Widget _buildBody(
      BuildContext context, ExchangeRequest request, String myUid) {
    final iAmSender = request.senderUid == myUid;
    final otherName = iAmSender ? request.receiverName : request.senderName;
    final otherUid = iAmSender ? request.receiverUid : request.senderUid;

    return Scaffold(
      appBar: AppBar(title: Text('Exchange with $otherName')),
      body: _busy
          ? const Stack(children: [
              Positioned.fill(child: Opacity(opacity: 0.5, child: ColoredBox(color: Colors.black12))),
              Center(child: CircularProgressIndicator()),
            ])
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    RequestStatusChip(status: request.status),
                    const Spacer(),
                    if (request.sessionScheduledFor != null)
                      Text(
                        'Scheduled: ${request.sessionScheduledFor!.toLocal()}'
                            .substring(0, 16),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
                if (request.status == RequestStatus.countered) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: iAmSender
                          ? Colors.amber.withValues(alpha: 0.12)
                          : AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: iAmSender
                            ? Colors.amber.withValues(alpha: 0.35)
                            : AppTheme.primaryColor.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          iAmSender ? Icons.swap_calls_rounded : Icons.hourglass_empty_rounded,
                          size: 18,
                          color: iAmSender ? const Color(0xFFD97706) : AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            iAmSender
                                ? '$otherName requested a change to this exchange: they want to learn "${request.effectiveOfferedSkillName}" instead of "${request.offeredSkillName}". You can accept or decline below.'
                                : 'You requested a counter-offer to learn "${request.effectiveOfferedSkillName}". Waiting for $otherName to accept or decline.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: iAmSender
                                  ? const Color(0xFF92400E)
                                  : AppTheme.primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('The deal',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 12),
                        _dealRow(
                            icon: Icons.arrow_upward,
                            label: 'You give',
                            value: iAmSender
                                ? request.effectiveOfferedSkillName
                                : request.effectiveRequestedSkillName),
                        _dealRow(
                            icon: Icons.arrow_downward,
                            label: 'You get',
                            value: iAmSender
                                ? request.effectiveRequestedSkillName
                                : request.effectiveOfferedSkillName),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ExchangeTimelineCard(request: request),
                const SizedBox(height: 16),
                // ---- AI learning plan (accepted onward).
                if (request.status.isAcceptedLike) ...[
                  LearningPlanCard(
                    plan: request.learningPlan,
                    generating: _generatingPlan,
                    onGenerate: () => _generatePlan(request),
                  ),
                  const SizedBox(height: 16),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // ---- Incoming pending: receiver decides.
                    if (!iAmSender && request.status == RequestStatus.pending) ...[
                      FilledButton(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.accept),
                        child: const Text('Accept'),
                      ),
                      OutlinedButton(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.reject),
                        child: const Text('Reject'),
                      ),
                      OutlinedButton(
                        onPressed: () => _showCounterSheet(request),
                        child: const Text('Counter-offer'),
                      ),
                    ],
                    // ---- Countered: sender decides.
                    if (iAmSender && request.status == RequestStatus.countered) ...[
                      FilledButton(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.acceptCounterOffer),
                        child: const Text('Accept counter-offer'),
                      ),
                      OutlinedButton(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.rejectCounterOffer),
                        child: const Text('Reject counter-offer'),
                      ),
                    ],
                    // ---- Completion handshake.
                    if (request.status == RequestStatus.accepted) ...[
                      FilledButton.tonal(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.markComplete),
                        child: const Text('Mark as completed'),
                      ),
                    ],
                    if (request.status ==
                        RequestStatus.awaitingConfirmation) ...[
                      FilledButton.tonal(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.confirmCompletion),
                        child: const Text('Confirm completion'),
                      ),
                      OutlinedButton(
                        onPressed: () => _perform(
                            request, myUid, RequestAction.rejectCompletion),
                        child: const Text('Not done yet'),
                      ),
                    ],
                    // ---- Session: recurring meetings throughout the exchange.
                    if (request.status.isAcceptedLike &&
                        request.status != RequestStatus.completed) ...[
                      PressableScale(
                        onTap: () =>
                            context.push('/sessions/${request.id}/enter'),
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF32C985), Color(0xFF00C49F)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF32C985).withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.videocam_rounded, color: Colors.white, size: 22),
                              SizedBox(width: 8),
                              Text(
                                'Open Video Session (Jitsi)',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    // ---- Schedule (pending/countered only).
                    if (request.status == RequestStatus.pending ||
                        request.status == RequestStatus.countered) ...[
                      OutlinedButton.icon(
                        onPressed: () => _showScheduleSheet(request, myUid),
                        icon: const Icon(Icons.event_outlined),
                        label: Text(request.sessionScheduledFor == null
                            ? 'Propose session time'
                            : 'Change / accept time'),
                      ),
                    ],
                    // ---- Rate after completion.
                    if (request.status == RequestStatus.completed) ...[
                      if ((iAmSender && !request.ratedBySender) ||
                          (!iAmSender && !request.ratedByReceiver))
                        FilledButton.icon(
                          onPressed: () => ReviewDialog.show(
                            context,
                            requestId: request.id,
                            otherName: otherName,
                            onSubmitted: () {
                              ref.invalidate(completedRequestsProvider);
                              if (mounted) setState(() {});
                            },
                          ),
                          icon: const Icon(Icons.star_outline),
                          label: const Text('Rate exchange'),
                        )
                      else
                        const Chip(label: Text('You already rated')),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => _exchangeAgain(request),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Exchange again'),
                      ),
                      SessionRecapCard(request: request),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => context.push('/chat/$otherUid'),
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: const Text('Chat'),
                    ),
                  ],
                ),
                // ---- Shared learning log (accepted onward).
                if (request.status.isAcceptedLike) ...[
                  const SizedBox(height: 16),
                  LearningLogCard(
                    requestId: request.id,
                    myUid: myUid,
                    myName: ref.read(meProvider).value?.name ?? 'Member',
                    noteController: _noteController,
                    onSubmit: () => _addNote(request),
                  ),
                ],
              ],
            ),
    );
  }

  Future<void> _showScheduleSheet(ExchangeRequest request, String myUid) async {
    DateTime picked = DateTime.now().add(const Duration(days: 1));
    final acceptMode = request.sessionScheduledFor != null &&
        request.sessionProposedBy != myUid;
    if (!acceptMode) {
      final date = await showDatePicker(
        context: context,
        initialDate: picked,
        firstDate: DateTime.now(),
        lastDate: DateTime.now().add(const Duration(days: 365)),
      );
      if (date == null || !mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: const TimeOfDay(hour: 17, minute: 0),
      );
      if (time == null) return;
      picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);

      // Soft availability check against the partner's preferences — a hint,
      // never a block.
      final iAmSender = request.senderUid == myUid;
      final other = await ref
          .read(userRepositoryProvider)
          .getUser(iAmSender ? request.receiverUid : request.senderUid);
      final prefs = other?.preferredDays ?? const <int>[];
      final timePrefs = other?.preferredTimes ?? const <String>[];
      final dayOk =
          prefs.isEmpty || prefs.contains(picked.weekday);
      String? windowOf(DateTime dt) {
        if (dt.hour < 12) return 'morning';
        if (dt.hour < 17) return 'afternoon';
        return 'evening';
      }

      final timeOk = timePrefs.isEmpty ||
          timePrefs.contains(windowOf(picked));
      if (mounted && (!dayOk || !timeOk)) {
        final name = other?.name.split(' ').first ?? 'Your partner';
        final parts = <String>[
          if (!dayOk) 'different days',
          if (!timeOk) '${windowOf(picked)} times',
        ];
        final proceed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Outside their usual availability'),
            content: Text(
                '$name usually prefers ${parts.join(' and ')}. You can still '
                'propose this — they simply might move it.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Adjust')),
              FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Propose anyway')),
            ],
          ),
        );
        if (proceed != true) return;
      }
    }
    await _run(() async {
      await ref.read(requestsRepositoryProvider).scheduleSession(
            widget.requestId,
            myUid,
            accept: acceptMode,
            proposedAt: acceptMode ? null : picked,
          );
      if (mounted) {
        showAppMessage(context,
            acceptMode ? 'Session time confirmed.' : 'Session time proposed.');
      }
    });
  }

  Widget _dealRow(
      {required IconData icon, required String label, required String value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text('$label: ',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          Expanded(
            child: Text(value,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          ),
        ],
      ),
    );
  }
}
