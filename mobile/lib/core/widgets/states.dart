import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'branded_loader.dart';

/// Whole-screen or in-page loading state. Uses the branded pulse loader so
/// waiting still feels like the product instead of a bare spinner.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Loading…'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(child: BrandedLoader(label: label));
  }
}

/// Friendly empty state: a soft gradient plate with an icon, a short headline,
/// an explanation of what will appear here, and an optional call to action.
///
/// Empty screens are the first thing a new user sees, so they carry the
/// product's voice instead of a grey icon and "No data".
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  /// Tighter layout for empty states embedded inside cards or lists.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final plate = compact ? 56.0 : 76.0;

    return Center(
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: 28, vertical: compact ? 20 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: plate,
              height: plate,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0x33C89BF0), Color(0x1AE879F9)]
                      : const [Color(0x1F7515D5), Color(0x14A020F0)],
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: plate * 0.44,
                color: dark ? AppTheme.darkAccent : AppTheme.primaryColor,
              ),
            ),
            SizedBox(height: compact ? 12 : 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: (compact
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.titleLarge)
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                    height: 1.5,
                  ),
                ),
              ),
            ],
            if (action != null) ...[
              SizedBox(height: compact ? 14 : 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Error state with a human headline, the technical detail folded away, and a
/// retry affordance. Never dumps a raw exception at the user as the headline.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = error.toString();
    final friendly = _friendly(detail);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppTheme.dangerColor.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.cloud_off_rounded,
                  size: 34, color: AppTheme.dangerColor),
            ),
            const SizedBox(height: 18),
            Text(
              friendly.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                friendly.message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                  height: 1.5,
                ),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Technical details',
                  style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline)),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Maps raw Firebase/platform text to a headline + explanation.
  ({String title, String message}) _friendly(String raw) {
    final text = raw.toLowerCase();
    if (text.contains('permission-denied')) {
      return (
        title: 'You don\'t have access',
        message: 'This action is not allowed for your account. If you think '
            'that is wrong, try signing in again.',
      );
    }
    if (text.contains('unavailable') ||
        text.contains('network') ||
        text.contains('socket') ||
        text.contains('timeout')) {
      return (
        title: 'Can\'t reach SkillSwap',
        message: 'Check your internet connection — everything you see is '
            'saved and will sync once you are back online.',
      );
    }
    if (text.contains('not-found') || text.contains('not found')) {
      return (
        title: 'Nothing here',
        message: 'This item may have been removed or the link is out of date.',
      );
    }
    return (
      title: 'Something went wrong',
      message: 'That didn\'t work. Try again in a moment — if it keeps '
          'happening, restart the app.',
    );
  }
}

/// Inline banner for a secondary request that failed (e.g. "couldn't load
/// suggestions") without taking over the whole screen.
class InlineNotice extends StatelessWidget {
  const InlineNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.color = AppTheme.infoColor,
    this.onRetry,
  });

  final String message;
  final IconData icon;
  final Color color;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.field),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: color,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
