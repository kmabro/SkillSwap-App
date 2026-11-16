import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'pressable_scale.dart';

/// The app's standard surface card.
///
/// Every "card" in the product should look like this: white (or dark surface),
/// 20 px radius, hairline border, and an optional soft shadow for surfaces that
/// float above content. Use it instead of hand-rolling `Container` +
/// `BoxDecoration` so radii, borders and shadows stay consistent.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.elevated = false,
    this.gradient,
    this.borderColor,
    this.margin = EdgeInsets.zero,
    this.radius = AppRadii.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Adds the soft lift shadow (hero cards, sheets, floating actions).
  final bool elevated;

  /// Optional fill gradient; replaces the surface colour.
  final Gradient? gradient;

  /// Optional accent border (e.g. a tinted card for warnings).
  final Color? borderColor;

  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final border = borderColor ??
        (dark ? Colors.white.withValues(alpha: 0.07) : const Color(0x0F1E1430));

    final card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? theme.colorScheme.surface : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: elevated && !dark ? AppShadows.card : null,
      ),
      child: child,
    );

    if (onTap == null) return card;
    return PressableScale(onTap: onTap, child: card);
  }
}

/// Section title with an optional subtitle and trailing action. Replaces the
/// ad-hoc `Padding + Text` headers scattered across screens.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 12, 10),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                gradient: AppGradients.brand,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: Colors.white),
            ),
            const SizedBox(width: 9),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(subtitle!, style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 17),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded icon plate used in stats, empty states and feature rows.
///
/// `tone: IconTone.gradient` paints the brand gradient (primary emphasis);
/// `tone: IconTone.dimension` adds a floating colored glow for a dimensional
/// "3D icon" feel on premium cards; `tone: IconTone.soft` paints a 12 % tint
/// of [color] (supporting emphasis).
class IconPlate extends StatelessWidget {
  const IconPlate({
    super.key,
    required this.icon,
    this.color = AppTheme.primaryColor,
    this.size = 38,
    this.tone = IconTone.soft,
  });

  final IconData icon;
  final Color color;
  final double size;
  final IconTone tone;

  @override
  Widget build(BuildContext context) {
    final gradientTone = tone == IconTone.gradient;
    final dimension = tone == IconTone.dimension;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: gradientTone || dimension
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color,
                  Color.lerp(color, AppTheme.secondaryColor, 0.7)!
                ],
              )
            : null,
        color: gradientTone || dimension ? null : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border:
            gradientTone ? null : Border.all(color: color.withValues(alpha: 0.18)),
        // Dimension tone: a colored drop glow under the plate so the icon
        // appears to float a few millimetres above the card.
        boxShadow: dimension
            ? [
                BoxShadow(
                  color: color.withValues(alpha: isDark ? 0.45 : 0.35),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: gradientTone || dimension ? Colors.white : color,
      ),
    );
  }
}

enum IconTone { soft, gradient, dimension }

/// Small status pill (`Available`, `Pending`, `3 vouched`, …).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.filled = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border:
            filled ? null : Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.1,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
