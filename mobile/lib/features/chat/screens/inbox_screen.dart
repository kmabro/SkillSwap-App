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
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';

class InboxScreen extends ConsumerWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myUid = ref.watch(currentUidProvider) ?? '';
    final conversations = ref.watch(conversationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Messages'),
      ),
      body: MeshAtmosphere(
        child: conversations.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(error: e),
          data: (allConversations) {
            if (allConversations.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: EmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'No messages yet',
                    message:
                        'Connect with peers and start swapping skills to chat here.',
                    action: FilledButton.icon(
                      onPressed: () => context.go('/explore'),
                      icon: const Icon(Icons.explore_rounded, size: 18),
                      label: const Text('Explore Skills & Peers'),
                    ),
                  ),
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async => ref.refresh(conversationsProvider),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                itemCount: allConversations.length,
                itemBuilder: (context, i) => FadeIn(
                  delay: Duration(milliseconds: 25 * (i % 8)),
                  child: _ConversationTile(
                    conversation: allConversations[i],
                    myUid: myUid,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A conversation row: avatar, name + preview (bolder when unread) and the
/// time with a unread-count badge on the right.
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
