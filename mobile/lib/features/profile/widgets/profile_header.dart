import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/floating_orb.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/models/user_profile.dart';

/// Profile hero: a brand-gradient cover with soft light blooms, the avatar
/// framed in a glow ring straddling its lower edge, the identity block and a
/// stat strip (rating · exchanges · response rate) sitting on the seam.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.profile,
    required this.trust,
    this.dynamicRating,
    this.isSelf = false,
  });

  final UserProfile profile;
  final TrustMetrics trust;
  final double? dynamicRating;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveRating = dynamicRating ?? profile.averageRating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _Cover(
          avatar: GlowAvatar(
            profile: profile,
            radius: 40,
            showOnlineDot: !isSelf,
          ),
        ),
        const SizedBox(height: 50),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Column(
            children: [
              Text(
                profile.name,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 2),
              Text('@${profile.username}', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AvailabilityBadge(status: profile.availabilityStatus),
                  if (!isSelf && profile.isOnline) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF22C55E),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const Text(
                            'Active now',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF16A34A),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              _StatStrip(
                rating: effectiveRating != null
                    ? effectiveRating.toStringAsFixed(1)
                    : '—',
                exchanges: '${profile.completedExchanges}',
                responseRate: trust.responseRate == null
                    ? '—'
                    : '${trust.responseRate!.toStringAsFixed(0)}%',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Gradient cover with decorative light blooms; [avatar] is centered on its
/// bottom edge and hangs over the content below.
class _Cover extends StatelessWidget {
  const _Cover({required this.avatar});

  final Widget avatar;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(AppRadii.hero),
          ),
          child: Container(
            height: 128,
            decoration: const BoxDecoration(gradient: AppGradients.brandRich),
            child: const Stack(
              children: [
                Positioned(
                  left: -36,
                  top: -48,
                  child: FloatingOrb(
                    size: 160,
                    color: Colors.white,
                    alpha: 0.14,
                    drift: Offset(9, 11),
                    duration: Duration(seconds: 8),
                  ),
                ),
                Positioned(
                  right: 34,
                  top: 24,
                  child: _Bloom(size: 84, alpha: 0.12),
                ),
                Positioned(
                  right: -28,
                  bottom: -40,
                  child: _Bloom(size: 130, alpha: 0.16),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: -44,
          left: 0,
          right: 0,
          child: Center(child: avatar),
        ),
      ],
    );
  }
}

/// Soft radial light used to break up large gradient surfaces.
class _Bloom extends StatelessWidget {
  const _Bloom({required this.size, required this.alpha});

  final double size;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [Colors.white.withValues(alpha: alpha), Colors.transparent],
        ),
      ),
    );
  }
}

/// Rating · exchanges · response rate in a 2026 Bento card.
class _StatStrip extends StatelessWidget {
  const _StatStrip({
    required this.rating,
    required this.exchanges,
    required this.responseRate,
  });

  final String rating;
  final String exchanges;
  final String responseRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BentoCard(
      padding: const EdgeInsets.symmetric(vertical: 14),
      radius: 20,
      accentGlow: AppTheme.primaryColor,
      child: Row(
        children: [
          Expanded(
            child: _Stat(
              context,
              value: '★ $rating',
              label: 'Rating',
              valueColor: theme.brightness == Brightness.light
                  ? AppTheme.warningColor
                  : AppTints.warning(Brightness.dark).color,
            ),
          ),
          const _StatDivider(),
          Expanded(child: _Stat(context, value: exchanges, label: 'Exchanges')),
          const _StatDivider(),
          Expanded(
              child: _Stat(context, value: responseRate, label: 'Response')),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(
    this.context, {
    required this.value,
    required this.label,
    this.valueColor,
  });

  final BuildContext context;
  final String value;
  final String label;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 16.5,
            color: valueColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11.5,
            letterSpacing: 0.1,
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}
