import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A soft glowing sphere that drifts on a slow loop — decorative depth for
/// hero surfaces and feature cards. Each instance runs one repeating
/// controller, so keep to two or three per screen; on low-end devices the
/// drift is what makes gradient surfaces feel alive without real 3D assets.
class FloatingOrb extends StatefulWidget {
  const FloatingOrb({
    super.key,
    this.size = 120,
    this.color = Colors.white,
    this.alpha = 0.16,
    this.drift = const Offset(18, 12),
    this.duration = const Duration(seconds: 7),
  });

  final double size;
  final Color color;
  final double alpha;

  /// Peak drift distance in logical pixels (the orb glides ±[drift]).
  final Offset drift;
  final Duration duration;

  @override
  State<FloatingOrb> createState() => _FloatingOrbState();
}

class _FloatingOrbState extends State<FloatingOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Ease the raw value into a smooth back-and-forth glide.
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(
            widget.drift.dx * math.sin(t * math.pi),
            widget.drift.dy * math.cos(t * math.pi),
          ),
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                widget.color.withValues(alpha: widget.alpha),
                widget.color.withValues(alpha: 0),
              ]),
            ),
          ),
        );
      },
    );
  }
}
