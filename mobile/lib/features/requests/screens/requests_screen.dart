import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/repository_providers.dart';

/// Requests inbox with Incoming / Outgoing / Active tabs (web parity).
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUid = ref.watch(currentUidProvider);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTabIndex.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Requests'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Incoming'),
              Tab(text: 'Outgoing'),
              Tab(text: 'Active'),
            ],
          ),
        ),
        body: MeshAtmosphere(
          child: TabBarView(
            children: [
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
                emptyMessage: 'Send a request from a match card or a profile.',
              ),
              _RequestList(
                provider: activeRequestsProvider,
                myUid: myUid ?? '',
                emptyIcon: Icons.swap_horiz,
                emptyTitle: 'No active exchanges',
                emptyMessage: 'Accepted exchanges show up here until completed.',
              ),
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
/// the partner's avatar, and the teach ⇄ learn pair spelled out.
class _RequestTile extends StatelessWidget {
  const _RequestTile({required this.request, required this.myUid});

  final ExchangeRequest request;
  final String myUid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final iAmSender = request.senderUid == myUid;
    final otherName = iAmSender ? request.receiverName : request.senderName;
    final give = iAmSender
        ? request.effectiveOfferedSkillName
        : request.effectiveRequestedSkillName;
    final get = iAmSender
        ? request.effectiveRequestedSkillName
        : request.effectiveOfferedSkillName;
    final tint = requestStatusTint(request.status, theme.brightness);
    final successTint = AppTints.success(theme.brightness);
    final infoTint = AppTints.info(theme.brightness);
    final createdAt = request.createdAt;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      child: BentoCard(
        onTap: () => context.push('/requests/${request.id}'),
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
                        RequestStatusChip(status: request.status),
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
