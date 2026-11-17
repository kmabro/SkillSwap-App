import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/app_notification.dart';
import '../../../services/repository_providers.dart';

enum _NotificationFilter { all, unread }

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _NotificationFilter _filter = _NotificationFilter.all;

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final repo = ref.watch(notificationsRepositoryProvider);
    final uid = ref.watch(currentUidProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) async {
              if (uid == null) return;
              if (action == 'read_all') {
                Haptics.selection();
                await repo.markAllRead(uid);
                if (context.mounted) {
                  showAppMessage(context, 'All notifications marked as read.');
                }
              } else if (action == 'clear_all') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Clear all notifications?'),
                    content: const Text(
                        'This will permanently delete all your notifications. Are you sure?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Clear All'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  Haptics.light();
                  await repo.clearAll(uid);
                  if (context.mounted) {
                    showAppMessage(context, 'Notifications cleared.');
                  }
                }
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'read_all',
                child: Row(
                  children: [
                    Icon(Icons.done_all_rounded, size: 18),
                    SizedBox(width: 10),
                    Text('Mark all as read'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'clear_all',
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_rounded, size: 18, color: theme.colorScheme.error),
                    const SizedBox(width: 10),
                    Text('Clear all notifications',
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: MeshAtmosphere(
        child: notificationsAsync.when(
          loading: () => const SkeletonList(),
          error: (e, _) => ErrorView(error: e),
          data: (allList) {
            final unreadCount = allList.where((n) => !n.isRead).length;
            final filtered = _filter == _NotificationFilter.all
                ? allList
                : allList.where((n) => !n.isRead).toList();

            return Column(
              children: [
                // Filter pill tabs: All vs Unread
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text('All (${allList.length})'),
                        selected: _filter == _NotificationFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _NotificationFilter.all),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text('Unread ($unreadCount)'),
                        selected: _filter == _NotificationFilter.unread,
                        onSelected: (_) =>
                            setState(() => _filter = _NotificationFilter.unread),
                      ),
                      const Spacer(),
                      if (unreadCount > 0)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: uid == null
                              ? null
                              : () async {
                                  Haptics.selection();
                                  await repo.markAllRead(uid);
                                },
                          icon: const Icon(Icons.done_all_rounded, size: 16),
                          label: const Text('Mark read', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 12),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: _filter == _NotificationFilter.unread
                                ? const EmptyState(
                                    icon: Icons.mark_email_read_outlined,
                                    title: "You're all caught up!",
                                    message: 'No unread notifications right now.',
                                  )
                                : const EmptyState(
                                    icon: Icons.notifications_none_rounded,
                                    title: 'No notifications yet',
                                    message:
                                        'Swap proposals, exchange updates, and reviews will appear here.',
                                  ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => ref.refresh(notificationsProvider),
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final n = filtered[i];
                              final tint = _typeTint(n.type, theme.brightness);
                              return FadeIn(
                                delay: Duration(milliseconds: 20 * (i % 8)),
                                child: Dismissible(
                                  key: ValueKey(n.id),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.symmetric(horizontal: 20),
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.error,
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                  onDismissed: (_) {
                                    Haptics.light();
                                    unawaited(repo.deleteNotification(n.id));
                                  },
                                  child: _NotificationCard(
                                    notification: n,
                                    tint: tint,
                                    onTap: () async {
                                      if (uid != null && !n.isRead) {
                                        await repo.markRead(uid, n.id);
                                      }
                                      if (n.route != null &&
                                          n.route!.isNotEmpty &&
                                          context.mounted) {
                                        unawaited(context.push(n.route!));
                                      }
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static AppTint _typeTint(NotificationType type, Brightness brightness) {
    final onSurface = brightness == Brightness.light
        ? AppTheme.textColor
        : AppTheme.darkText;
    switch (type) {
      case NotificationType.request:
        return AppTints.brand(brightness);
      case NotificationType.completionConfirmation:
        return AppTints.success(brightness);
      case NotificationType.rating:
        return AppTints.warning(brightness);
      case NotificationType.newMatch:
        return AppTints.info(brightness);
      case NotificationType.system:
        return AppTint(
          color: onSurface.withValues(alpha: 0.55),
          container: onSurface.withValues(alpha: 0.06),
          onContainer: onSurface.withValues(alpha: 0.62),
        );
    }
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.tint,
    required this.onTap,
  });

  final AppNotification notification;
  final AppTint tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUnread = !notification.isRead;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: isUnread
              ? tint.container.withValues(alpha: 0.85)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUnread
                ? tint.color.withValues(alpha: 0.35)
                : theme.colorScheme.outlineVariant,
          ),
          boxShadow: isUnread
              ? [
                  BoxShadow(
                    color: tint.color.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconPlate(
                  icon: _typeIcon(notification.type),
                  color: isUnread ? tint.color : tint.onContainer,
                  size: 38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.message,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                      if (notification.createdAt != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          _relativeTime(notification.createdAt!),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: isUnread ? 0.75 : 0.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isUnread) ...[
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        gradient: AppGradients.brand,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _typeIcon(NotificationType type) => switch (type) {
        NotificationType.request => Icons.swap_horiz_rounded,
        NotificationType.completionConfirmation => Icons.task_alt_rounded,
        NotificationType.rating => Icons.star_rounded,
        NotificationType.newMatch => Icons.people_alt_rounded,
        NotificationType.system => Icons.info_outline_rounded,
      };

  String _relativeTime(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp.toLocal());
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${timestamp.toLocal().month}/${timestamp.toLocal().day}';
  }
}
