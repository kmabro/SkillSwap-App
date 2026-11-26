import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/request_lifecycle.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../domain/models/skill.dart';
import '../../../services/repository_providers.dart';
import '../../reviews/widgets/review_dialog.dart';

/// Requests inbox with Active / Incoming / Outgoing / Completed tabs.
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUid = ref.watch(currentUidProvider);
    final activeCount = ref.watch(activeRequestsProvider).value?.length ?? 0;
    final incomingCount = ref.watch(incomingRequestsProvider).value?.length ?? 0;
    final outgoingCount = ref.watch(outgoingRequestsProvider).value?.length ?? 0;
    final completedCount = ref.watch(completedRequestsProvider).value?.length ?? 0;

    return DefaultTabController(
      length: 4,
      initialIndex: initialTabIndex.clamp(0, 3),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Exchanges'),
        ),
        body: MeshAtmosphere(
          child: Column(
            children: [
              Builder(
                builder: (context) {
                  final tabController = DefaultTabController.of(context);
                  return AnimatedBuilder(
                    animation: tabController,
                    builder: (context, _) {
                      final current = tabController.index;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? AppTheme.darkSurface
                                : Colors.black.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Active',
                                  icon: Icons.swap_horiz_rounded,
                                  count: activeCount,
                                  isSelected: current == 0,
                                  onTap: () => tabController.animateTo(0),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Incoming',
                                  icon: Icons.call_received_rounded,
                                  count: incomingCount,
                                  isSelected: current == 1,
                                  onTap: () => tabController.animateTo(1),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Outgoing',
                                  icon: Icons.call_made_rounded,
                                  count: outgoingCount,
                                  isSelected: current == 2,
                                  onTap: () => tabController.animateTo(2),
                                ),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Completed',
                                  icon: Icons.task_alt_rounded,
                                  count: completedCount,
                                  isSelected: current == 3,
                                  onTap: () => tabController.animateTo(3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _RequestList(
                      provider: activeRequestsProvider,
                      myUid: myUid ?? '',
                      emptyIcon: Icons.swap_horiz_rounded,
                      emptyTitle: 'No active exchanges',
                      emptyMessage:
                          'Accepted exchanges show up here. You can hold video meetings and track shared notes.',
                    ),
                    _RequestList(
                      provider: incomingRequestsProvider,
                      myUid: myUid ?? '',
                      emptyIcon: Icons.inbox_outlined,
                      emptyTitle: 'No incoming requests',
                      emptyMessage: 'When someone wants to exchange skills with you, '
                          'requests appear here.',
                    ),
                    _RequestList(
                      provider: outgoingRequestsProvider,
                      myUid: myUid ?? '',
                      emptyIcon: Icons.outbound_outlined,
                      emptyTitle: 'No outgoing requests',
                      emptyMessage: 'Send a request from a match card, explore, or a profile.',
                    ),
                    _RequestList(
                      provider: completedRequestsProvider,
                      myUid: myUid ?? '',
                      emptyIcon: Icons.task_alt_rounded,
                      emptyTitle: 'No completed exchanges yet',
                      emptyMessage:
                          'When you finish learning and teaching skills with peers, your swap history appears here.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestTabPill extends StatelessWidget {
  const _RequestTabPill({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    this.count = 0,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.surface
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 13,
                color: isSelected ? AppTheme.primaryColor : Colors.grey,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? theme.colorScheme.onSurface
                      : Colors.grey,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : theme.colorScheme.onSurface.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : Colors.grey.shade700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList({
    required this.provider,
    required this.myUid,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyMessage,
  });

  final StreamProvider<List<ExchangeRequest>> provider;
  final String myUid;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyMessage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(provider);
    return async.when(
      loading: () => const SkeletonCardList(),
      error: (e, _) => ErrorView(error: e),
      data: (requests) {
        if (requests.isEmpty) {
          return EmptyState(
              icon: emptyIcon, title: emptyTitle, message: emptyMessage);
        }
        return RefreshIndicator(
          onRefresh: () async => ref.refresh(provider),
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: requests.length,
            itemBuilder: (context, i) => FadeIn(
              delay: Duration(milliseconds: 30 * (i % 8)),
              child: _RequestTile(request: requests[i], myUid: myUid),
            ),
          ),
        );
      },
    );
  }
}

/// Status-tinted exchange card: a colored lifecycle band on the left edge,
/// the partner's avatar, teach ⇄ learn pair, and direct inline action buttons.
class _RequestTile extends ConsumerStatefulWidget {
  const _RequestTile({required this.request, required this.myUid});

  final ExchangeRequest request;
  final String myUid;

  @override
  ConsumerState<_RequestTile> createState() => _RequestTileState();
}

class _RequestTileState extends ConsumerState<_RequestTile> {
  bool _busy = false;
  bool _localRated = false;

  Future<void> _perform(
    RequestAction action, {
    String? counterSkillId,
    String? counterSkillName,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(requestsRepositoryProvider).performAction(
            widget.request.id,
            widget.myUid,
            action: action,
            counterSkillId: counterSkillId,
            counterSkillName: counterSkillName,
          );
      if (mounted) showAppMessage(context, 'Updated.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showCounterSheet() async {
    final senderSkills = await ref
        .read(skillsRepositoryProvider)
        .userSkills(widget.request.senderUid);
    final offered = senderSkills
        .where((s) => s.kind == SkillKind.offered)
        .toList();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => CounterOfferSheet(
        request: widget.request,
        offeredSkills: offered,
        onCounterSelected: (skill) {
          _perform(
            RequestAction.counterOffer,
            counterSkillId: skill.skillId,
            counterSkillName: skill.displayLabel,
          );
        },
      ),
    );
  }

  Widget _buildInlineActions(
      BuildContext context, bool iAmSender, String otherUid) {
    final status = widget.request.status;
    final hasRated = (iAmSender
            ? widget.request.ratedBySender
            : widget.request.ratedByReceiver) ||
        _localRated;

    if (_busy) {
      return const Padding(
        padding: EdgeInsets.only(top: 10),
        child: SizedBox(
          height: 22,
          width: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final buttons = <Widget>[];

    // Incoming Pending: Accept, Counter, Decline
    if (!iAmSender && status == RequestStatus.pending) {
      buttons.add(
        FilledButton.icon(
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
          onPressed: () => _perform(RequestAction.accept),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text(
            'Accept',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
      buttons.add(
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: _showCounterSheet,
          child: const Text('Counter', style: TextStyle(fontSize: 12.5)),
        ),
      );
      buttons.add(
        TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: Theme.of(context).colorScheme.error,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          ),
          onPressed: () => _perform(RequestAction.reject),
          child: const Text('Decline', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }
    // Countered: Sender decides
    else if (iAmSender && status == RequestStatus.countered) {
      buttons.add(
        FilledButton.icon(
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
          onPressed: () => _perform(RequestAction.acceptCounterOffer),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text(
            'Accept Change',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
      buttons.add(
        TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => _perform(RequestAction.rejectCounterOffer),
          child: const Text('Decline', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }
    // Accepted: Active exchange actions
    else if (status == RequestStatus.accepted) {
      buttons.add(
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          ),
          onPressed: () => context.push('/sessions/${widget.request.id}/enter'),
          icon: const Icon(Icons.videocam_rounded, size: 16),
          label: const Text(
            'Join Call',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
      buttons.add(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: () => context.push('/chat/$otherUid'),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
          label: const Text('Chat', style: TextStyle(fontSize: 12.5)),
        ),
      );
      buttons.add(
        TextButton(
          style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Finish exchange?'),
                content: const Text(
                  'Exchanges can span weeks or months with multiple sessions. Only finish when both of you have completed your full learning journey.\n\nAre you sure you want to finish this exchange?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Keep Active'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Yes, Finish'),
                  ),
                ],
              ),
            );
            if (confirm == true) {
              await _perform(RequestAction.markComplete);
            }
          },
          child: const Text('Finish', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }
    // Awaiting Confirmation
    else if (status == RequestStatus.awaitingConfirmation) {
      buttons.add(
        FilledButton.icon(
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          ),
          onPressed: () => _perform(RequestAction.confirmCompletion),
          icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
          label: const Text(
            'Confirm Done',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
      buttons.add(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: () => context.push('/chat/$otherUid'),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
          label: const Text('Chat', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }
    // Completed: Rate & Chat
    else if (status == RequestStatus.completed) {
      if (!hasRated) {
        buttons.add(
          FilledButton.icon(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            ),
            onPressed: () {
              final otherName = iAmSender
                  ? widget.request.receiverName
                  : widget.request.senderName;
              ReviewDialog.show(
                context,
                requestId: widget.request.id,
                otherName: otherName,
                onSubmitted: () {
                  if (mounted) setState(() => _localRated = true);
                  ref.invalidate(completedRequestsProvider);
                },
              );
            },
            icon: const Icon(Icons.star_rounded, size: 16),
            label: const Text(
              'Leave Review',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        );
      } else {
        buttons.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.star_rounded, size: 16, color: Color(0xFFD97706)),
                SizedBox(width: 4),
                Text(
                  'Rated',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD97706),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      buttons.add(
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          onPressed: () => context.push('/chat/$otherUid'),
          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
          label: const Text('Chat', style: TextStyle(fontSize: 12.5)),
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: buttons,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iAmSender = widget.request.senderUid == widget.myUid;
    final otherName =
        iAmSender ? widget.request.receiverName : widget.request.senderName;
    final otherUid =
        iAmSender ? widget.request.receiverUid : widget.request.senderUid;
    final give = iAmSender
        ? widget.request.effectiveOfferedSkillName
        : widget.request.effectiveRequestedSkillName;
    final get = iAmSender
        ? widget.request.effectiveRequestedSkillName
        : widget.request.effectiveOfferedSkillName;
    final tint = requestStatusTint(widget.request.status, theme.brightness);
    final successTint = AppTints.success(theme.brightness);
    final infoTint = AppTints.info(theme.brightness);
    final createdAt = widget.request.createdAt;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      child: BentoCard(
        onTap: () => context.push('/requests/${widget.request.id}'),
        padding: EdgeInsets.zero,
        radius: 20,
        accentGlow: tint.color,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(
                width: 4.5,
                decoration: BoxDecoration(
                  color: tint.color,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(20),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserAvatar(name: otherName, radius: 23),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                otherName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                            if (createdAt != null)
                              Text(
                                DateFormat('d MMM').format(createdAt.toLocal()),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        _SkillFlowRow(
                          icon: Icons.north_east_rounded,
                          color: successTint.onContainer,
                          text: 'You teach · $give',
                        ),
                        const SizedBox(height: 4),
                        _SkillFlowRow(
                          icon: Icons.south_west_rounded,
                          color: infoTint.onContainer,
                          text: 'You learn · $get',
                        ),
                        if (widget.request.status == RequestStatus.countered) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: iAmSender
                                  ? Colors.amber.withValues(alpha: 0.12)
                                  : AppTheme.primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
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
                                  size: 16,
                                  color: iAmSender ? const Color(0xFFD97706) : AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    iAmSender
                                        ? '$otherName proposed a change: they want to learn "$give" instead.'
                                        : 'You proposed a counter-offer for "$get". Waiting for $otherName to respond.',
                                    style: TextStyle(
                                      fontSize: 11.5,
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
                        const SizedBox(height: 10),
                        RequestStatusChip(status: widget.request.status),
                        _buildInlineActions(context, iAmSender, otherUid),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One teach/learn line: a tinted direction arrow and the skill name.
class _SkillFlowRow extends StatelessWidget {
  const _SkillFlowRow({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class CounterOfferSheet extends StatefulWidget {
  const CounterOfferSheet({
    super.key,
    required this.request,
    required this.offeredSkills,
    required this.onCounterSelected,
  });

  final ExchangeRequest request;
  final List<UserSkill> offeredSkills;
  final ValueChanged<UserSkill> onCounterSelected;

  @override
  State<CounterOfferSheet> createState() => _CounterOfferSheetState();
}

class _CounterOfferSheetState extends State<CounterOfferSheet> {
  UserSkill? _selectedSkill;

  @override
  void initState() {
    super.initState();
    final candidates = widget.offeredSkills
        .where((s) => s.skillId != widget.request.offeredSkillId)
        .toList();
    if (candidates.isNotEmpty) {
      _selectedSkill = candidates.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final candidates = widget.offeredSkills
        .where((s) => s.skillId != widget.request.offeredSkillId)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.swap_calls_rounded,
                        color: AppTheme.primaryColor, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Propose Counter-Offer',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Ask ${widget.request.senderName} to teach a different skill',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Current proposal summary
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ORIGINAL PROPOSAL',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.school_outlined,
                            size: 15, color: AppTheme.primaryColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'They teach: ${widget.request.offeredSkillName}',
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.handshake_outlined,
                            size: 15, color: AppTheme.secondaryColor),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'You teach: ${widget.request.requestedSkillName}',
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              const Text(
                'Choose what you would like to learn instead:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),

              if (candidates.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${widget.request.senderName} has not listed any other skills to teach. You can accept their current offer or send them a message in Chat.',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                )
              else
                ...candidates.map((skill) {
                  final isSelected = _selectedSkill?.skillId == skill.skillId;
                  return InkWell(
                    onTap: () => setState(() => _selectedSkill = skill),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryColor.withValues(alpha: 0.1)
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : Colors.black.withValues(alpha: 0.02)),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primaryColor
                              : (isDark
                                  ? Colors.white12
                                  : Colors.black.withValues(alpha: 0.08)),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: isSelected
                                ? AppTheme.primaryColor
                                : Colors.grey,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  skill.displayLabel,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                if (skill.category.isNotEmpty)
                                  Text(
                                    '${skill.level.label} · ${skill.category}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),

              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _selectedSkill == null
                    ? null
                    : () {
                        Navigator.pop(context);
                        widget.onCounterSelected(_selectedSkill!);
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text(
                  'Send Counter-Offer',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
