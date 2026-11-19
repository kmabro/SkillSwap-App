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
                              const SizedBox(width: 4),
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Incoming',
                                  icon: Icons.call_received_rounded,
                                  count: incomingCount,
                                  isSelected: current == 1,
                                  onTap: () => tabController.animateTo(1),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _RequestTabPill(
                                  label: 'Outgoing',
                                  icon: Icons.call_made_rounded,
                                  count: outgoingCount,
                                  isSelected: current == 2,
                                  onTap: () => tabController.animateTo(2),
                                ),
                              ),
                              const SizedBox(width: 4),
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.surface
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
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: isSelected ? AppTheme.primaryColor : Colors.grey,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? Theme.of(context).colorScheme.onSurface
                      : Colors.grey,
                ),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 3.5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor
                      : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.10),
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
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Counter-offer: ask for a different skill',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            if (offered.isEmpty)
              const ListTile(
                  title: Text('The sender offers no other skills to pick.')),
            for (final UserSkill skill in offered)
              ListTile(
                leading: const Icon(Icons.school_outlined),
                title: Text(skill.displayLabel),
                subtitle: Text('${skill.level.label} · ${skill.category}'),
                enabled: skill.skillId != widget.request.offeredSkillId,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _perform(
                    RequestAction.counterOffer,
                    counterSkillId: skill.skillId,
                    counterSkillName: skill.displayLabel,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineActions(
      BuildContext context, bool iAmSender, String otherUid) {
    final status = widget.request.status;
    final hasRated = iAmSender
        ? widget.request.ratedBySender
        : widget.request.ratedByReceiver;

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
            onPressed: () =>
                context.push('/requests/${widget.request.id}/rate'),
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
