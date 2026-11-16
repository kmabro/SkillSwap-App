import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/aurora_background.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/ui_kit.dart';

/// SharedPreferences flag guarding the first-run onboarding.
const onboardingDoneKey = 'onboarding_done_v1';

/// Three-slide first-run intro shown once before the welcome screen:
/// the pitch (1), how it works (2), and the call to action (3).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    unawaited(HapticFeedback.lightImpact());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(onboardingDoneKey, true);
    } catch (_) {
      // Fail open: a storage hiccup must not trap the user in onboarding.
    }
    if (mounted) context.go('/welcome');
  }

  Future<void> _next() async {
    unawaited(HapticFeedback.selectionClick());
    if (_page < 2) {
      await _controller.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == 2;
    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: const [
                    _IntroSlide(),
                    _HowItWorksSlide(),
                    _ReadySlide(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                child: Row(
                  children: [
                    // A skip affordance on every slide but the last, where
                    // the primary button takes over the flow.
                    if (!isLast)
                      TextButton(
                        onPressed: _finish,
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.55),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Center(
                        child: _DotRow(page: _page),
                      ),
                    ),
                    SizedBox(
                      width: 128,
                      child: GradientButton(
                        label: isLast ? 'Get started' : 'Next',
                        icon: isLast ? Icons.swap_horiz_rounded : null,
                        onPressed: _next,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Slide 1 — the mark, the name, the one-line pitch.
class _IntroSlide extends StatelessWidget {
  const _IntroSlide();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(flex: 2),
          // Logo inside a soft gradient halo, matching the welcome screen.
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
            ),
            child: Center(
              child: Container(
                width: 168,
                height: 168,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    AppTheme.primaryColor.withValues(alpha: 0.16),
                    AppTheme.secondaryColor.withValues(alpha: 0.05),
                    Colors.transparent,
                  ]),
                ),
                child: Center(
                  child: Image.asset(
                    'assets/images/skillswap-logo-no-bg.png',
                    height: 128,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.swap_horiz_rounded,
                      size: 96,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FadeIn(
            delay: const Duration(milliseconds: 250),
            child: Text(
              'SkillSwap',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    foreground: Paint()
                      ..shader = AppGradients.brand
                          .createShader(const Rect.fromLTWH(0, 0, 220, 60)),
                  ),
            ),
          ),
          const SizedBox(height: 8),
          FadeIn(
            delay: const Duration(milliseconds: 350),
            child: Text(
              'Exchange skills, not money.\nTeach what you know. Learn what you need.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.66),
                    height: 1.5,
                  ),
            ),
          ),
          const Spacer(flex: 3),
        ],
      ),
    );
  }
}

/// Slide 2 — the three-step loop: post, match, swap.
class _HowItWorksSlide extends StatelessWidget {
  const _HowItWorksSlide();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeIn(
            child: Text(
              'How it works',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 24),
          const _Step(
            icon: Icons.school_outlined,
            title: 'Share your skills',
            body: 'Post what you can teach — from guitar to Python.',
          ),
          const _Step(
            icon: Icons.explore_outlined,
            title: 'Find your match',
            body: 'We pair you with people who want exactly what you offer.',
          ),
          const _Step(
            icon: Icons.swap_horiz_rounded,
            title: 'Swap & grow',
            body: 'Meet, teach each other, and build your reputation.',
          ),
        ],
      ),
    );
  }
}

/// Slide 3 — the invite: one strong visual, one promise, one CTA.
class _ReadySlide extends StatelessWidget {
  const _ReadySlide();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(flex: 2),
          FadeIn(
            child: Center(
              child: Container(
                width: 132,
                height: 132,
                decoration: const BoxDecoration(
                  gradient: AppGradients.brand,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x407515D5),
                      blurRadius: 28,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.swap_horiz_rounded,
                  size: 64,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          FadeIn(
            delay: const Duration(milliseconds: 150),
            child: Text(
              'Ready to swap?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 8),
          FadeIn(
            delay: const Duration(milliseconds: 250),
            child: Text(
              'Your first match could be one skill away.\nCreate a free account to get started.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.66),
                    height: 1.5,
                  ),
            ),
          ),
          const Spacer(flex: 3),
        ],
      ),
    );
  }
}

/// One how-it-works row: tinted icon plate, bold title, one-line body.
class _Step extends StatelessWidget {
  const _Step({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = AppTints.brand(theme.brightness);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: FadeIn(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconPlate(icon: icon, color: tint.color, size: 42),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Animated page indicator: the active dot stretches into a brand pill.
class _DotRow extends StatelessWidget {
  const _DotRow({required this.page});

  final int page;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.22);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: i == page ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == page ? null : muted,
              gradient: i == page ? AppGradients.brand : null,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ],
      ],
    );
  }
}
