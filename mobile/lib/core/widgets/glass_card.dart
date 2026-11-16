import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Frosted-glass surface: translucent fill, hairline light border and an
/// ambient shadow, with optional background blur. Use it where the
/// translucency can actually read — over gradients, imagery or colorful
/// backdrops (hero cards, the floating nav). On plain surfaces prefer
/// [AppCard]; glass over glass turns to mush.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.blur = 0,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadii.card,
    this.onTap,
    this.fillAlpha,
  });

  final Widget child;

  /// Background blur sigma. 0 renders pure translucency (cheaper); use
  /// 12–18 over vivid gradients for the frosted look.
  final double blur;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  /// Override the glass fill alpha (light theme). Defaults: 0.72 light,
  /// 0.07 dark.
  final double? fillAlpha;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark
        ? Colors.white.withValues(alpha: fillAlpha ?? 0.07)
        : Colors.white.withValues(alpha: fillAlpha ?? 0.72);
    final border = dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.65);

    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: AppShadows.glass,
      ),
      child: child,
    );

    Widget content;
    if (blur > 0) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: surface,
        ),
      );
    } else {
      content = surface;
    }

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: content,
      ),
    );
  }
}
