import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/aurora_background.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../services/repository_providers.dart';
import '../controllers/auth_controller.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(authStateProvider).value;
    final me = ref.watch(meProvider).value;
    final myRole = ref.watch(myRoleProvider);
    final isAdmin = myRole == 'admin' || myRole == 'super_admin';
    final isLoggedIn = authUser != null;
    return Scaffold(
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(flex: 2),
                // Logo sits inside a soft gradient halo so it reads as a mark,
                // not a pasted image.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.easeOutBack,
                  builder: (context, t, child) => Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child:
                        Transform.scale(scale: 0.85 + 0.15 * t, child: child),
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
                              color: Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FadeIn(
                  delay: const Duration(milliseconds: 250),
                  child: Text(
                    'SkillSwap',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          foreground: Paint()
                            ..shader = AppGradients.brand.createShader(
                                const Rect.fromLTWH(0, 0, 220, 60)),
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
                const SizedBox(height: 26),
                const FadeIn(
                  delay: Duration(milliseconds: 420),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _FeaturePill(icon: Icons.school_outlined, label: 'Teach'),
                      SizedBox(width: 8),
                      _FeaturePill(
                          icon: Icons.explore_outlined, label: 'Learn'),
                      SizedBox(width: 8),
                      _FeaturePill(
                          icon: Icons.swap_horiz_rounded, label: 'Swap'),
                    ],
                  ),
                ),
                const Spacer(flex: 3),
                if (isLoggedIn) ...[
                  FadeIn(
                    delay: const Duration(milliseconds: 400),
                    child: Text(
                      'Signed in as ${me?.name.isNotEmpty == true ? me!.name : authUser.email}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FadeIn(
                    delay: const Duration(milliseconds: 450),
                    child: GradientButton(
                      label: 'Continue to App',
                      onPressed: () => context.go(isAdmin ? '/admin' : '/home'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeIn(
                    delay: const Duration(milliseconds: 550),
                    child: OutlinedButton(
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).logout(),
                      child: const Text('Log out / Switch account'),
                    ),
                  ),
                ] else ...[
                  FadeIn(
                    delay: const Duration(milliseconds: 450),
                    child: GradientButton(
                      label: 'Log in',
                      onPressed: () => context.go('/login'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FadeIn(
                    delay: const Duration(milliseconds: 550),
                    child: OutlinedButton(
                      onPressed: () => context.go('/register'),
                      child: const Text('Create an account'),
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
}

/// Small trust-building feature chip on the welcome screen.
class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppTheme.darkAccent : AppTheme.primaryColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
