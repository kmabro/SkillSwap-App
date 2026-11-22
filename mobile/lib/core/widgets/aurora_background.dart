import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Decorative backdrop for full-screen auth surfaces: soft brand-gradient
/// blobs fading into the scaffold background. Purely cosmetic — content
/// renders on top via [child].
class AuroraBackground extends StatelessWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final strength = dark ? 0.30 : 0.16;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child:
              ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
        ),
        Positioned(
          top: -110,
          right: -70,
          child: _blob(
              AppTheme.primaryColor.withValues(alpha: strength), 280),
        ),
        Positioned(
          bottom: -90,
          left: -80,
          child: _blob(
              AppTheme.secondaryColor.withValues(alpha: strength * 0.85),
              300),
        ),
        Positioned(
          top: 190,
          left: -60,
          child: _blob(
              AppTheme.primaryColor.withValues(alpha: strength * 0.55),
              220),
        ),
        child,
      ],
    );
  }

  Widget _blob(Color color, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [
            color,
            color.withValues(alpha: 0),
          ]),
        ),
      );
}
