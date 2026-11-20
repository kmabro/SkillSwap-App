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

enum _ChatFolder { inbox, archived }

final _latestMessageForConversationProvider =
    StreamProvider.family<ChatMessage?, String>((ref, conversationId) {
  if (conversationId.isEmpty) return Stream.value(null);
  return ref
      .watch(chatRepositoryProvider)
      .watchMessages(conversationId, limit: 1)
      .map((msgs) => msgs.isNotEmpty ? msgs.last : null);
});

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});

  @override
  ConsumerState<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends ConsumerState<InboxScreen> {
  _ChatFolder _folder = _ChatFolder.inbox;
  bool _isSearching = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider) ?? '';
    final conversationsAsync = ref.watch(conversationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Search conversations…',
                  border: InputBorder.none,
                ),
              )
            : Text(_folder == _ChatFolder.inbox ? 'Conversations' : 'Archived'),
        actions: [
          IconButton(
            tooltip: _isSearching ? 'Close search' : 'Search',
            icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),
          PopupMenuButton<_ChatFolder>(
            tooltip: 'Filter',
            icon: const Icon(Icons.tune_rounded),
            initialValue: _folder,
            onSelected: (folder) => setState(() => _folder = folder),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _ChatFolder.inbox,
                child: Row(
                  children: [
                    const Icon(Icons.inbox_rounded, size: 20),
                    const SizedBox(width: 12),
                    const Text('Inbox'),
                    const Spacer(),
                    if (_folder == _ChatFolder.inbox)
                      const Icon(Icons.check, size: 18, color: AppTheme.primaryColor),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _ChatFolder.archived,
                child: Row(
                  children: [
                    const Icon(Icons.archive_outlined, size: 20),
                    const SizedBox(width: 12),
                    const Text('Archived'),
                    const Spacer(),
                    if (_folder == _ChatFolder.archived)
                      const Icon(Icons.check, size: 18, color: AppTheme.primaryColor),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: MeshAtmosphere(
        child: conversationsAsync.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(error: e),
          data: (allConversations) {
            // Filter out deleted conversations for this user
            final activeConversations = allConversations.where((c) {
              if (c.isDeletedFor(myUid)) return false;
              if (_folder == _ChatFolder.inbox) {
                return !c.isArchivedFor(myUid);
              } else {
                return c.isArchivedFor(myUid);
              }
            }).toList();

            // Filter by search query if any
            final filtered = _searchQuery.isEmpty
                ? activeConversations
                : activeConversations.where((c) {
                    final otherUid = c.otherUid(myUid);
                    final otherProfile = ref.watch(userProfileProvider(otherUid)).value;
                    final username = otherProfile?.username.toLowerCase() ?? '';
                    final name = otherProfile?.name.toLowerCase() ?? '';
                    final preview = c.lastMessagePreview.toLowerCase();
                    return username.contains(_searchQuery) ||
                        name.contains(_searchQuery) ||
                        preview.contains(_searchQuery);
                  }).toList();

            if (filtered.isEmpty) {
              if (_searchQuery.isNotEmpty) {
                return const Center(
                  child: EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No matches found',
                    message: 'Try searching with a different username or word.',
                  ),
                );
              }
              if (_folder == _ChatFolder.archived) {
                return const Center(
                  child: EmptyState(
                    icon: Icons.archive_outlined,
                    title: 'No archived chats',
                    message: 'Chats you archive will appear here.',
                  ),
                );
              }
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: filtered.length,
                itemBuilder: (context, i) => FadeIn(
                  delay: Duration(milliseconds: 25 * (i % 8)),
                  child: _ConversationTile(
                    conversation: filtered[i],
                    myUid: myUid,
                    isArchivedFolder: _folder == _ChatFolder.archived,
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

/// A conversation row matching Fiverr-style messaging:
/// - Tap avatar opens profile directly
/// - Shows @username for unique identity
/// - Accurate "Me: " or partner preview
/// - Three-dots menu (Mark unread, Archive/Unarchive, Delete)
/// - Unread badge with 1..9, 9+ formatting
class _ConversationTile extends ConsumerWidget {
  const _ConversationTile({
    required this.conversation,
    required this.myUid,
    required this.isArchivedFolder,
  });

  final Conversation conversation;
  final String myUid;
  final bool isArchivedFolder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final otherUid = conversation.otherUid(myUid);
    final profileAsync = ref.watch(userProfileProvider(otherUid));
    final unread = conversation.unreadFor(myUid);
    final isMarkedUnread = conversation.isMarkedUnreadFor(myUid);
    final hasUnread = unread > 0 || isMarkedUnread;
    final theme = Theme.of(context);

    return profileAsync.when(
      loading: () => const _ConversationSkeleton(),
      error: (e, _) => ListTile(
        title: const Text('User'),
        subtitle: Text(conversation.lastMessagePreview),
        onTap: () => context.push('/chat/$otherUid'),
      ),
      data: (user) {
        final latestMsg = conversation.lastMessagePreview.isEmpty
            ? ref
                .watch(
                    _latestMessageForConversationProvider(conversation.id))
                .value
            : null;

        final lastAt = conversation.lastMessageAt ?? latestMsg?.createdAt;
        final username = user?.username.isNotEmpty == true
            ? '@${user!.username}'
            : (user?.name.isNotEmpty == true ? user!.name : 'User');

        final isOnline = user?.lastSeenAt != null &&
            DateTime.now().difference(user!.lastSeenAt!).abs().inMinutes < 5;

        // Preview text with dynamic message fallback
        final String previewText;
        if (conversation.lastMessagePreview.isNotEmpty) {
          if (conversation.lastMessageSenderUid == myUid) {
            previewText = 'Me: ${conversation.lastMessagePreview}';
          } else {
            previewText = conversation.lastMessagePreview;
          }
        } else if (latestMsg != null) {
          final isMine = latestMsg.senderUid == myUid;
          if (latestMsg.text.isNotEmpty) {
            previewText = isMine ? 'Me: ${latestMsg.text}' : latestMsg.text;
          } else if (latestMsg.attachmentUrl != null &&
              latestMsg.attachmentUrl!.isNotEmpty) {
            final filePart = latestMsg.attachmentType == 'image'
                ? '📷 Photo'
                : '📎 ${latestMsg.displayFileName}';
            previewText = isMine ? 'Me: $filePart' : filePart;
          } else {
            previewText = 'Tap to start chatting';
          }
        } else {
          previewText = 'Tap to start chatting';
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: hasUnread
                    ? AppTheme.primaryColor.withValues(alpha: 0.35)
                    : theme.colorScheme.outlineVariant,
              ),
              boxShadow: hasUnread
                  ? [
                      BoxShadow(
                        color: AppTheme.primaryColor.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => context.push('/chat/$otherUid'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Row(
                  children: [
                    // Avatar with Fiverr-style green online badge
                    GestureDetector(
                      onTap: () => context.push('/profile/$otherUid'),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          UserAvatar(profile: user, radius: 24),
                          if (isOnline)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981), // Fiverr green dot
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: theme.colorScheme.surface,
                                    width: 2.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF10B981)
                                          .withValues(alpha: 0.45),
                                      blurRadius: 4,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Username & preview
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (lastAt != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  _relativeTime(lastAt),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    color: hasUnread
                                        ? AppTheme.primaryColor
                                        : theme.colorScheme.onSurface.withValues(alpha: 0.55),
                                    fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  previewText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
                                    color: hasUnread
                                        ? theme.colorScheme.onSurface
                                        : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                  ),
                                ),
                              ),
                              if (unread > 0) ...[
                                const SizedBox(width: 8),
                                // Real incoming messages unread counter badge (1, 2, 3...)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6.5, vertical: 2),
                                  constraints: const BoxConstraints(
                                      minWidth: 20, minHeight: 20),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryColor,
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppTheme.primaryColor
                                            .withValues(alpha: 0.35),
                                        blurRadius: 4,
                                        offset: const Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ] else if (isMarkedUnread) ...[
                                const SizedBox(width: 8),
                                // WhatsApp-style solid green indicator dot ONLY when manually marked unread
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF25D366), // WhatsApp vibrant green
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF25D366)
                                            .withValues(alpha: 0.5),
                                        blurRadius: 4,
                                        spreadRadius: 1,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Three-dots menu (Fiverr style)
                    PopupMenuButton<String>(
                      tooltip: 'Options',
                      icon: const Icon(Icons.more_vert_rounded, size: 20),
                      padding: EdgeInsets.zero,
                      onSelected: (action) async {
                        final chatRepo = ref.read(chatRepositoryProvider);
                        if (action == 'read') {
                          await chatRepo.markConversationRead(conversation.id, myUid);
                        } else if (action == 'unread') {
                          await chatRepo.markConversationUnread(conversation.id, myUid);
                        } else if (action == 'archive') {
                          await chatRepo.archiveConversation(conversation.id, myUid, archive: true);
                        } else if (action == 'unarchive') {
                          await chatRepo.archiveConversation(conversation.id, myUid, archive: false);
                        } else if (action == 'delete') {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete conversation?'),
                              content: const Text(
                                  'This conversation will be removed from your inbox. Are you sure?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Theme.of(ctx).colorScheme.error,
                                  ),
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await chatRepo.deleteConversation(conversation.id, myUid);
                          }
                        }
                      },
                      itemBuilder: (context) => [
                        if (hasUnread)
                          const PopupMenuItem(
                            value: 'read',
                            child: Row(
                              children: [
                                Icon(Icons.mark_chat_read_outlined, size: 18),
                                SizedBox(width: 10),
                                Text('Mark as read'),
                              ],
                            ),
                          )
                        else
                          const PopupMenuItem(
                            value: 'unread',
                            child: Row(
                              children: [
                                Icon(Icons.mark_chat_unread_outlined, size: 18),
                                SizedBox(width: 10),
                                Text('Mark as unread'),
                              ],
                            ),
                          ),
                        if (isArchivedFolder)
                          const PopupMenuItem(
                            value: 'unarchive',
                            child: Row(
                              children: [
                                Icon(Icons.unarchive_outlined, size: 18),
                                SizedBox(width: 10),
                                Text('Move to Inbox'),
                              ],
                            ),
                          )
                        else
                          const PopupMenuItem(
                            value: 'archive',
                            child: Row(
                              children: [
                                Icon(Icons.archive_outlined, size: 18),
                                SizedBox(width: 10),
                                Text('Move to Archive'),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                              SizedBox(width: 10),
                              Text('Delete', style: TextStyle(color: Colors.redAccent)),
                            ],
                          ),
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

  String _relativeTime(DateTime t) {
    final local = t.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);

    if (diff.inDays == 0 && local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    if (diff.inDays == 1 || (diff.inDays == 0 && local.day != now.day)) {
      return 'Yesterday';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    if (local.year == now.year) {
      return '${months[local.month - 1]} ${local.day}';
    }
    return '${local.month}/${local.day}/${local.year.toString().substring(2)}';
  }
}

/// Placeholder mirroring the real conversation row while its profile loads.
class _ConversationSkeleton extends StatelessWidget {
  const _ConversationSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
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
