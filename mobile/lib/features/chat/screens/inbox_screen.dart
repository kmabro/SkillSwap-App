import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/models/chat_message.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  final _searchController = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showNewChatSheet(BuildContext context, String myUid) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _NewChatSheet(myUid: myUid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider) ?? '';
    final conversations = ref.watch(conversationsProvider);
    final activeRequests = ref.watch(activeRequestsProvider).value ?? const [];
    final incomingRequests = ref.watch(incomingRequestsProvider).value ?? const [];
    final theme = Theme.of(context);

    // Collect partners from active and pending requests so user can chat instantly
    final partnerUids = <String>{};
    final partnerRequests = <ExchangeRequest>[];
    for (final req in [...activeRequests, ...incomingRequests]) {
      final otherUid = req.senderUid == myUid ? req.receiverUid : req.senderUid;
      if (otherUid.isNotEmpty && otherUid != myUid && partnerUids.add(otherUid)) {
        partnerRequests.add(req);
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
        actions: [
          IconButton(
            tooltip: 'New Conversation',
            icon: const Icon(Icons.edit_square),
            onPressed: () => _showNewChatSheet(context, myUid),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-chat-fab',
        icon: const Icon(Icons.chat_rounded),
        label: const Text('New Chat'),
        onPressed: () => _showNewChatSheet(context, myUid),
      ),
      body: MeshAtmosphere(
        child: conversations.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(error: e),
          data: (allConversations) {
            final query = _filter.trim().toLowerCase();
            final filteredConversations = query.isEmpty
                ? allConversations
                : allConversations.where((c) {
                    return c.lastMessagePreview.toLowerCase().contains(query);
                  }).toList();

            final hasConversations = allConversations.isNotEmpty;
            final hasPartners = partnerRequests.isNotEmpty;

            if (!hasConversations && !hasPartners) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: EmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No conversations yet',
                    message:
                        'Connect with your swap partners or find matches to start learning together.',
                    action: Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: () => context.push('/matches'),
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Explore Matches'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.go('/explore'),
                          icon: const Icon(Icons.explore_rounded, size: 18),
                          label: const Text('Explore Skills'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async => ref.refresh(conversationsProvider),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 80),
                children: [
                  // Search bar
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: theme.colorScheme.outlineVariant),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _filter = v),
                        decoration: InputDecoration(
                          hintText: 'Search messages...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _filter.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _filter = '');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                  ),

                  // Partner suggestions strip (if user has active swaps)
                  if (hasPartners && query.isEmpty) ...[
                    Row(
                      children: [
                        const Icon(Icons.swap_horiz_rounded,
                            size: 17, color: AppTheme.primaryColor),
                        const SizedBox(width: 6),
                        Text(
                          'Exchange Partners',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${partnerRequests.length} active',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 84,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: partnerRequests.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) {
                          final req = partnerRequests[i];
                          final isSender = req.senderUid == myUid;
                          final otherUid =
                              isSender ? req.receiverUid : req.senderUid;
                          final otherName =
                              isSender ? req.receiverName : req.senderName;
                          return InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => context.push('/chat/$otherUid'),
                            child: Container(
                              width: 76,
                              padding: const EdgeInsets.symmetric(
                                  vertical: 8, horizontal: 4),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                    color: theme.colorScheme.outlineVariant),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  UserAvatar(name: otherName, radius: 20),
                                  const SizedBox(height: 5),
                                  Text(
                                    otherName.split(' ').first,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Conversations list
                  if (hasConversations) ...[
                    Row(
                      children: [
                        const Icon(Icons.chat_bubble_outline_rounded,
                            size: 16, color: AppTheme.primaryColor),
                        const SizedBox(width: 6),
                        Text(
                          'Recent Conversations',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (int i = 0; i < filteredConversations.length; i++)
                      FadeIn(
                        delay: Duration(milliseconds: 25 * (i % 8)),
                        child: _ConversationTile(
                          conversation: filteredConversations[i],
                          myUid: myUid,
                        ),
                      ),
                  ] else if (hasPartners) ...[
                    // No chats yet, but has exchange partners: direct list
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                            color: theme.colorScheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.forum_rounded,
                                    color: AppTheme.primaryColor, size: 20),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Start your first conversation',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Tap any partner above or below to chat',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          for (final req in partnerRequests) ...[
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: UserAvatar(
                                name: req.senderUid == myUid
                                    ? req.receiverName
                                    : req.senderName,
                                radius: 22,
                              ),
                              title: Text(
                                req.senderUid == myUid
                                    ? req.receiverName
                                    : req.senderName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                'Exchange: ${req.effectiveOfferedSkillName} ⇄ ${req.effectiveRequestedSkillName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                ),
                                onPressed: () {
                                  final otherUid = req.senderUid == myUid
                                      ? req.receiverUid
                                      : req.senderUid;
                                  context.push('/chat/$otherUid');
                                },
                                child: const Text('Chat'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Modal sheet to start a new chat with any partner or match
class _NewChatSheet extends ConsumerWidget {
  const _NewChatSheet({required this.myUid});
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final activeRequests = ref.watch(activeRequestsProvider).value ?? const [];
    final incoming = ref.watch(incomingRequestsProvider).value ?? const [];
    final outgoing = ref.watch(outgoingRequestsProvider).value ?? const [];

    final partnerMap = <String, String>{};
    for (final req in [...activeRequests, ...incoming, ...outgoing]) {
      final isSender = req.senderUid == myUid;
      final otherUid = isSender ? req.receiverUid : req.senderUid;
      final otherName = isSender ? req.receiverName : req.senderName;
      if (otherUid.isNotEmpty && otherUid != myUid) {
        partnerMap[otherUid] = otherName;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.chat_bubble_rounded,
                    color: AppTheme.primaryColor),
                const SizedBox(width: 10),
                Text(
                  'Start a New Conversation',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (partnerMap.isEmpty) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No swap partners yet. Find matches or send exchange requests to chat!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/matches');
                },
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: const Text('Explore Matches'),
              ),
            ] else ...[
              Text(
                'Select a swap partner to message:',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(height: 8),
              for (final entry in partnerMap.entries)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  leading: UserAvatar(name: entry.value, radius: 22),
                  title: Text(
                    entry.value,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                  onTap: () {
                    Navigator.pop(context);
                    context.push('/chat/${entry.key}');
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A conversation row: avatar, name + preview (bolder when unread) and the
/// time with a gradient unread-count bubble on the right.
class _ConversationTile extends ConsumerWidget {
  const _ConversationTile({required this.conversation, required this.myUid});

  final Conversation conversation;
  final String myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final otherUid = conversation.otherUid(myUid);
    final profile = ref.watch(userProfileProvider(otherUid));
    final unread = conversation.unreadFor(myUid);
    final theme = Theme.of(context);

    return profile.when(
      loading: () => const _ConversationSkeleton(),
      error: (e, _) => ListTile(
        title: const Text('User'),
        subtitle: Text(conversation.lastMessagePreview),
        onTap: () => context.push('/chat/$otherUid'),
      ),
      data: (user) {
        final lastAt = conversation.lastMessageAt;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => context.push('/chat/$otherUid'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    UserAvatar(profile: user, radius: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.name ?? 'User',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight:
                                  unread > 0 ? FontWeight.w800 : FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            conversation.lastMessagePreview.isEmpty
                                ? 'Tap to start chatting'
                                : conversation.lastMessagePreview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight:
                                  unread > 0 ? FontWeight.w600 : FontWeight.w500,
                              color: unread > 0
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (lastAt != null)
                          Text(
                            _shortTime(lastAt),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              fontWeight:
                                  unread > 0 ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 20,
                          child: unread > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7),
                                  alignment: Alignment.center,
                                  decoration: const BoxDecoration(
                                    gradient: AppGradients.brand,
                                    borderRadius:
                                        BorderRadius.all(Radius.circular(999)),
                                  ),
                                  child: Text(
                                    '$unread',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _shortTime(DateTime t) {
    final local = t.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.month}/${local.day}';
  }
}

/// Placeholder mirroring the real conversation row while its profile loads.
class _ConversationSkeleton extends StatelessWidget {
  const _ConversationSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: const Row(
          children: [
            SkeletonBox(width: 48, height: 48, radius: 24),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 120, height: 13),
                  SizedBox(height: 8),
                  SkeletonBox(width: double.infinity, height: 11),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final userProfileProvider =
    StreamProvider.autoDispose.family<UserProfile?, String>((ref, uid) {
  return ref.watch(userRepositoryProvider).watchUser(uid);
});
