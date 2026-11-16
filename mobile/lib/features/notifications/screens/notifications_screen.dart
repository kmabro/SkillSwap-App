import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/app_notification.dart';
import '../../../services/repository_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final repo = ref.watch(notificationsRepositoryProvider);
    final uid = ref.watch(currentUidProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: uid == null
                ? null
                : () async {
                    await repo.markAllRead(uid);
                  },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: notifications.when(
        loading: () => const SkeletonList(),
        error: (e, _) => ErrorView(error: e),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none,
              title: 'No notifications',
              message: 'Requests, completions and reviews land here.',
            );
          }
          final brightness = Theme.of(context).brightness;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final n = list[i];
              return FadeIn(
                delay: Duration(milliseconds: 25 * (i % 8)),
                child: _NotificationCard(
                  notification: n,
                  tint: _typeTint(n.type, brightness),
                  onTap: () async {
                    if (uid != null && !n.isRead) {
                      await repo.markRead(uid, n.id);
                    }
                    if (n.route != null &&
                        n.route!.isNotEmpty &&
                        context.mounted) {
                      context.go(n.route!);
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Semantic tint per notification type, so the icon plate and the unread
  /// card wash tell you what happened at a glance.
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

/// A notification row: type-tinted icon plate, message, relative time —
/// unread ones carry a soft tint wash and a brand dot.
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
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Opacity(
        opacity: isUnread ? 1 : 0.72,
        child: Container(
          decoration: BoxDecoration(
            color: isUnread ? tint.container : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isUnread
                  ? tint.color.withValues(alpha: 0.28)
                  : theme.colorScheme.outlineVariant,
            ),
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
                    size: 36,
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
                          ),
                        ),
                        if (notification.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _relativeTime(notification.createdAt!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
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
      ),
    );
  }

  IconData _typeIcon(NotificationType type) => switch (type) {
        NotificationType.request => Icons.swap_horiz_rounded,
        NotificationType.completionConfirmation =>
          Icons.check_circle_rounded,
        NotificationType.rating => Icons.star_rounded,
        NotificationType.newMatch => Icons.person_add_alt_rounded,
        NotificationType.system => Icons.info_outline_rounded,
      };
}

/// Compact relative timestamp: 5m · 3h · 2d · 6w, then a short date.
String _relativeTime(DateTime timestamp) {
  final diff = DateTime.now().difference(timestamp.toLocal());
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  if (diff.inDays < 42) return '${diff.inDays ~/ 7}w';
  return '${timestamp.toLocal().month}/${timestamp.toLocal().day}';
}
