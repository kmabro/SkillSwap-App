import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Brand-consistent full-screen loader: the SkillSwap glyph inside a gently
/// pulsing gradient ring. Replaces bare [CircularProgressIndicator]s for
/// whole-screen loads so waiting still feels like the product.
class BrandedLoader extends StatefulWidget {
  const BrandedLoader({super.key, this.label, this.size = 72});

  final String? label;
  final double size;

  @override
  State<BrandedLoader> createState() => _BrandedLoaderState();
}

class _BrandedLoaderState extends State<BrandedLoader>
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
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScaleTransition(
            scale: Tween(begin: 0.92, end: 1.06)
                .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: const BoxDecoration(
                gradient: AppGradients.brand,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x337515D5),
                    blurRadius: 24,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Icon(
                Icons.swap_horiz_rounded,
                color: Colors.white,
                size: widget.size * 0.55,
              ),
            ),
          ),
          if (widget.label != null) ...[
            const SizedBox(height: 16),
            Text(widget.label!,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
                    )),
          ],
        ],
      ),
    );
  }
}

/// A single shimmering placeholder block. Compose freely — cards, rows,
/// avatars — for skeleton previews of a screen's real layout.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, this.width, this.height = 14, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.07);
    final highlight =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.16);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1 - 2 + 4 * t, 0),
                end: Alignment(0 + 4 * t, 0),
                colors: [base, highlight, base],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Skeleton preview of a user-list (avatar + two text lines), for inbox /
/// matches / top-users style feeds while their first page loads. Pass
/// [shrinkWrap] when embedding inside another scroll view.
class SkeletonList extends StatelessWidget {
  const SkeletonList({
    super.key,
    this.itemCount = 6,
    this.padding,
    this.shrinkWrap = false,
  });

  final int itemCount;
  final EdgeInsetsGeometry? padding;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: padding ?? const EdgeInsets.symmetric(vertical: 8),
      itemCount: itemCount,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      itemBuilder: (context, i) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SkeletonBox(width: 48, height: 48, radius: 24),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14),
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

/// Skeleton preview of the card-feed layout (rounded cards holding an avatar,
/// text lines and a chip row) — mirrors the real request/match cards so the
/// page doesn't reflow when data arrives.
class SkeletonCardList extends StatelessWidget {
  const SkeletonCardList({super.key, this.itemCount = 4, this.padding});

  final int itemCount;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: padding ?? const EdgeInsets.symmetric(vertical: 8, horizontal: 20),
      itemCount: itemCount,
      itemBuilder: (context, i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  SkeletonBox(width: 46, height: 46, radius: 23),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 130, height: 13),
                        SizedBox(height: 8),
                        SkeletonBox(width: 90, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const SkeletonBox(width: 96, height: 24, radius: 12),
                  const SizedBox(width: 8),
                  SkeletonBox(
                      width: MediaQuery.sizeOf(context).width * 0.28,
                      height: 24,
                      radius: 12),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton of the profile hero: gradient cover, overlapping avatar, name
/// lines and the stat strip — shown while the profile's first page loads.
class SkeletonProfileHeader extends StatelessWidget {
  const SkeletonProfileHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 112,
              decoration: const BoxDecoration(
                gradient: AppGradients.brandDeep,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(AppRadii.hero),
                ),
              ),
            ),
            const Positioned(bottom: -36, child: SkeletonBox(width: 76, height: 76, radius: 38)),
          ],
        ),
        const SizedBox(height: 48),
        const SkeletonBox(width: 160, height: 16, radius: 8),
        const SizedBox(height: 8),
        const SkeletonBox(width: 96, height: 11, radius: 6),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    children: [
                      SkeletonBox(width: 44, height: 16, radius: 8),
                      SizedBox(height: 6),
                      SkeletonBox(width: 60, height: 10, radius: 5),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
