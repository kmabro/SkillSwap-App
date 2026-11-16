import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import 'pressable_scale.dart';

/// 2026 Premium 3D & Glassmorphic UI Suite for SkillSwap.
/// Provides lightweight, hardware-accelerated 3D elements, specular glass cards,
/// bento containers, neon lighting effects, and ambient aurora mesh backgrounds.

/// Ambient animated aurora/mesh atmosphere layer that gives screens realistic
/// futuristic depth, luxury lighting, and soft organic glow.
class MeshAtmosphere extends StatefulWidget {
  const MeshAtmosphere({
    super.key,
    required this.child,
    this.primaryGlow = const Color(0xFF7515D5),
    this.secondaryGlow = const Color(0xFFA020F0),
    this.intensity = 0.12,
  });

  final Widget child;
  final Color primaryGlow;
  final Color secondaryGlow;
  final double intensity;

  @override
  State<MeshAtmosphere> createState() => _MeshAtmosphereState();
}

class _MeshAtmosphereState extends State<MeshAtmosphere>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _anim,
            builder: (context, _) {
              return CustomPaint(
                painter: _MeshAuroraPainter(
                  progress: _anim.value,
                  primaryColor: widget.primaryGlow,
                  secondaryColor: widget.secondaryGlow,
                  intensity: isDark ? widget.intensity * 1.5 : widget.intensity,
                  isDark: isDark,
                ),
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _MeshAuroraPainter extends CustomPainter {
  _MeshAuroraPainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
    required this.intensity,
    required this.isDark,
  });

  final double progress;
  final Color primaryColor;
  final Color secondaryColor;
  final double intensity;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final w = size.width;
    final h = size.height;

    final shift1 = math.sin(progress * math.pi) * 24;
    final shift2 = math.cos(progress * math.pi) * 20;

    // Orb 1: Upper-right violet bloom
    final p1 = Offset(w * 0.85 + shift1, h * 0.12 + shift2);
    final r1 = w * 0.65;
    final paint1 = Paint()
      ..shader = RadialGradient(
        colors: [
          primaryColor.withValues(alpha: intensity),
          primaryColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: p1, radius: r1));
    canvas.drawCircle(p1, r1, paint1);

    // Orb 2: Lower-left electric bloom
    final p2 = Offset(w * 0.15 - shift2, h * 0.45 + shift1);
    final r2 = w * 0.75;
    final paint2 = Paint()
      ..shader = RadialGradient(
        colors: [
          secondaryColor.withValues(alpha: intensity * 0.85),
          secondaryColor.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: p2, radius: r2));
    canvas.drawCircle(p2, r2, paint2);

    // Orb 3: Soft ambient lavender pool at center
    final p3 = Offset(w * 0.5 + shift2 * 0.5, h * 0.75 - shift1 * 0.5);
    final r3 = w * 0.55;
    final paint3 = Paint()
      ..shader = RadialGradient(
        colors: [
          AppTheme.accentLavender.withValues(alpha: intensity * 0.5),
          AppTheme.accentLavender.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: p3, radius: r3));
    canvas.drawCircle(p3, r3, paint3);
  }

  @override
  bool shouldRepaint(covariant _MeshAuroraPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isDark != isDark;
}

/// Text rendered with a luxury metallic/neon gradient shader.
class GradientText extends StatelessWidget {
  const GradientText(
    this.text, {
    super.key,
    required this.gradient,
    this.style,
    this.textAlign,
  });

  final String text;
  final Gradient gradient;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => gradient.createShader(
        Rect.fromLTWH(0, 0, bounds.width, bounds.height),
      ),
      child: Text(
        text,
        textAlign: textAlign,
        style: style,
      ),
    );
  }
}

/// 3D-styled layered Icon Plate with specular gloss, inner bevel, and drop glow.
class ThreeDIconPlate extends StatelessWidget {
  const ThreeDIconPlate({
    super.key,
    required this.icon,
    this.size = 46,
    this.primaryColor = AppTheme.primaryColor,
    this.secondaryColor = AppTheme.secondaryColor,
    this.iconColor = Colors.white,
    this.elevation = 6.0,
    this.showGloss = true,
  });

  final IconData icon;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;
  final Color iconColor;
  final double elevation;
  final bool showGloss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = size * 0.34;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          // Soft ambient floor shadow
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.40 : 0.12),
            blurRadius: elevation * 2,
            offset: Offset(0, elevation * 0.8),
          ),
          // Saturated neon drop glow
          BoxShadow(
            color: primaryColor.withValues(alpha: isDark ? 0.45 : 0.35),
            blurRadius: elevation * 2.2,
            offset: Offset(0, elevation * 0.6),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Base 3D gradient body
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primaryColor,
                  secondaryColor,
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.35),
                width: 1.2,
              ),
            ),
          ),
          // Top specular highlight curved sheen
          if (showGloss)
            Positioned(
              top: 1,
              left: 1,
              right: 1,
              height: size * 0.44,
              child: ClipRRect(
                borderRadius: BorderRadius.vertical(top: Radius.circular(radius - 1)),
                child: CustomPaint(
                  painter: _GlossPainter(),
                ),
              ),
            ),
          // Centered Icon with subtle 3D drop shadow
          Center(
            child: Icon(
              icon,
              size: size * 0.52,
              color: iconColor,
              shadows: [
                Shadow(
                  color: Colors.black.withValues(alpha: 0.30),
                  blurRadius: 4,
                  offset: const Offset(0, 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlossPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.45),
          Colors.white.withValues(alpha: 0.05),
        ],
      ).createShader(rect);

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.5)
      ..quadraticBezierTo(size.width * 0.5, size.height, 0, size.height * 0.5)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Premium Bento Card with 2026 layered glassmorphism, specular border gradients,
/// inner gloss reflection, and smooth interactive scaling.
class BentoCard extends StatelessWidget {
  const BentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.onTap,
    this.fillColor,
    this.accentGlow,
    this.gradient,
    this.elevated = true,
    this.showSpecularRim = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final VoidCallback? onTap;
  final Color? fillColor;
  final Color? accentGlow;
  final Gradient? gradient;
  final bool elevated;
  final bool showSpecularRim;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultBg = isDark
        ? AppTheme.darkSurface.withValues(alpha: 0.85)
        : Colors.white.withValues(alpha: 0.95);

    final content = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? (fillColor ?? defaultBg) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.85),
          width: 1.2,
        ),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
                if (accentGlow != null)
                  BoxShadow(
                    color: accentGlow!.withValues(alpha: isDark ? 0.30 : 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
              ]
            : null,
      ),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: padding,
                  child: child,
                ),
              ),
            ),
          ),
          if (showSpecularRim)
            Positioned(
              top: 0,
              left: 12,
              right: 12,
              height: 1.2,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      Colors.white.withValues(alpha: isDark ? 0.35 : 0.70),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    if (onTap == null) return content;
    return PressableScale(onTap: onTap, child: content);
  }
}

/// Visual 3D Centerpiece for "Find Your Matches".
/// Custom-drawn animated 3D isometric constellation of complementary skill nodes,
/// luminous connection ribbons, and floating depth elements.
///
/// Fully interactive: tapping triggers a smooth 3D orbit swap between Teach and Learn.
class ThreeDMatchVisual extends StatefulWidget {
  const ThreeDMatchVisual({super.key, this.height = 92});

  final double height;

  @override
  State<ThreeDMatchVisual> createState() => _ThreeDMatchVisualState();
}

class _ThreeDMatchVisualState extends State<ThreeDMatchVisual>
    with TickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat(reverse: true);

  late final AnimationController _swapAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  late final Animation<double> _swapCurve = CurvedAnimation(
    parent: _swapAnim,
    curve: Curves.easeInOutBack,
  );

  late final AnimationController _pulseAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void dispose() {
    _anim.dispose();
    _swapAnim.dispose();
    _pulseAnim.dispose();
    super.dispose();
  }

  void _handleTap() {
    Haptics.selection();
    _pulseAnim.forward(from: 0.0);
    if (_swapAnim.isCompleted) {
      _swapAnim.reverse();
    } else {
      _swapAnim.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Tap to swap Teach & Learn!',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: AnimatedBuilder(
            animation: Listenable.merge([_anim, _swapCurve, _pulseAnim]),
            builder: (context, _) {
              final scale = 1.0 + math.sin(_pulseAnim.value * math.pi) * 0.08;
              return Transform.scale(
                scale: scale,
                child: SizedBox(
                  height: widget.height,
                  width: widget.height * 1.35,
                  child: CustomPaint(
                    painter: _MatchPainter(
                      progress: _anim.value,
                      swapProgress: _swapCurve.value,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MatchPainter extends CustomPainter {
  _MatchPainter({
    required this.progress,
    required this.swapProgress,
  });

  final double progress;
  final double swapProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);

    final bob1 = math.sin(progress * math.pi * 2) * 3.5;
    final bob2 = math.cos(progress * math.pi * 2) * 3.5;

    // Semi-major and semi-minor orbital axes
    final rx = w * 0.28;
    final ry = h * 0.16;

    // Base angles so Node 1 starts at bottom-left and Node 2 starts at top-right
    final baseAngle1 = math.atan2(h * 0.15, -w * 0.28);
    final baseAngle2 = baseAngle1 + math.pi;

    // Swapping rotates both nodes along the 3D elliptical orbit
    final orbitAngle = swapProgress * math.pi;
    final angle1 = baseAngle1 + orbitAngle;
    final angle2 = baseAngle2 + orbitAngle;

    final p1 = Offset(
      center.dx + math.cos(angle1) * rx,
      center.dy + math.sin(angle1) * ry + bob1,
    );
    final p2 = Offset(
      center.dx + math.cos(angle2) * rx,
      center.dy + math.sin(angle2) * ry + bob2,
    );
    final cPoint = Offset(
      center.dx,
      center.dy + math.sin((progress + swapProgress) * math.pi) * 6,
    );

    // Glowing interconnecting ribbon
    final ribbonPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.20),
          AppTheme.accentLavender.withValues(alpha: 0.85),
          Colors.white.withValues(alpha: 0.95),
        ],
      ).createShader(Rect.fromPoints(p1, p2))
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..moveTo(p1.dx, p1.dy)
      ..quadraticBezierTo(cPoint.dx, cPoint.dy, p2.dx, p2.dy);

    // Ribbon glow
    final glowPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 9.0
      ..style = PaintingStyle.stroke
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

    canvas.drawPath(path, glowPaint);
    canvas.drawPath(path, ribbonPaint);

    // Dynamic 3D depth scaling
    final z1 = math.sin(angle1);
    final scale1 = 1.0 + z1 * 0.12;
    final scale2 = 1.0 - z1 * 0.12;

    // Floating 3D Node 1 (Teach)
    _draw3DNode(
      canvas: canvas,
      center: p1,
      radius: 19 * scale1,
      gradient: const [Color(0xFF7515D5), Color(0xFFA020F0)],
      icon: Icons.school_rounded,
      highlight: true,
    );

    // Floating 3D Node 2 (Learn)
    _draw3DNode(
      canvas: canvas,
      center: p2,
      radius: 22 * scale2,
      gradient: const [Color(0xFFA020F0), Color(0xFFDCC3FF)],
      icon: Icons.lightbulb_rounded,
      highlight: true,
    );

    // Micro Skill Tags: purely Teach and Learn
    final tag1Y = p1.dy > center.dy ? -23.0 : 25.0;
    _drawMicroTag(
      canvas,
      Offset(p1.dx, p1.dy + tag1Y),
      'Teach',
      const Color(0xFF7515D5),
    );

    final tag2Y = p2.dy > center.dy ? -23.0 : 25.0;
    _drawMicroTag(
      canvas,
      Offset(p2.dx, p2.dy + tag2Y),
      'Learn',
      const Color(0xFFA020F0),
    );
  }

  void _drawMicroTag(
    Canvas canvas,
    Offset pos,
    String text,
    Color accent, {
    bool highlight = false,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
          color: highlight ? Colors.white : Colors.white.withValues(alpha: 0.95),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    const padH = 6.0;
    const padV = 2.5;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: pos,
        width: textPainter.width + padH * 2,
        height: textPainter.height + padV * 2,
      ),
      const Radius.circular(999),
    );

    // Tag shadow & neon bloom
    final glowPaint = Paint()
      ..color = accent.withValues(alpha: highlight ? 0.60 : 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawRRect(rect, glowPaint);

    // Glass fill
    final bgPaint = Paint()
      ..color = highlight
          ? accent.withValues(alpha: 0.65)
          : Colors.black.withValues(alpha: 0.45);
    canvas.drawRRect(rect, bgPaint);

    // Specular border
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: highlight ? 0.85 : 0.60)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    canvas.drawRRect(rect, borderPaint);

    textPainter.paint(
      canvas,
      Offset(pos.dx - textPainter.width / 2, pos.dy - textPainter.height / 2),
    );
  }

  void _draw3DNode({
    required Canvas canvas,
    required Offset center,
    required double radius,
    required List<Color> gradient,
    required IconData icon,
    bool highlight = false,
  }) {
    // Drop shadow
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.45);
    canvas.drawCircle(center + const Offset(0, 4), radius, shadowPaint);

    // Neon glow
    final neonPaint = Paint()
      ..color = gradient.first.withValues(alpha: 0.40)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * 0.6);
    canvas.drawCircle(center, radius * 1.1, neonPaint);

    // Node body
    final bodyPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.45),
        radius: 0.9,
        colors: [
          Colors.white.withValues(alpha: 0.95),
          gradient.first,
          gradient.last,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, bodyPaint);

    // Border highlight
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, radius, borderPaint);

    // Glowing centered Icon glyph
    final textPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontSize: radius * 1.05,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          color: Colors.white,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.40),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - (textPainter.width / 2),
        center.dy - (textPainter.height / 2),
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _MatchPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.swapProgress != swapProgress;
}

/// Smooth count-up number with spring interpolation.
class CountUpNumber extends StatelessWidget {
  const CountUpNumber({
    super.key,
    required this.value,
    this.decimals = 0,
    this.fallback = '—',
    this.style,
  });

  final double? value;
  final int decimals;
  final String fallback;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (value == null) {
      return Text(fallback, style: style);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value!),
      duration: const Duration(milliseconds: 750),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        final text = decimals == 0
            ? val.round().toString()
            : val.toStringAsFixed(decimals);
        return Text(text, style: style);
      },
    );
  }
}

/// Neon pulsating dot for live statuses and availability.
class NeonPulseDot extends StatefulWidget {
  const NeonPulseDot({
    super.key,
    this.color = AppTheme.successColor,
    this.size = 9,
  });

  final Color color;
  final double size;

  @override
  State<NeonPulseDot> createState() => _NeonPulseDotState();
}

class _NeonPulseDotState extends State<NeonPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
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
        final glowAlpha = 0.25 + (_controller.value * 0.35);
        final scale = 1.0 + (_controller.value * 0.20);

        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: widget.size * 2.2 * scale,
              height: widget.size * 2.2 * scale,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: glowAlpha),
              ),
            ),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color,
                boxShadow: [
                  BoxShadow(
                    color: widget.color.withValues(alpha: 0.8),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

