import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../domain/enums.dart';
import '../../domain/logic/validators.dart';
import '../../domain/models/user_profile.dart';
import '../theme/app_theme.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    this.profile,
    this.url,
    this.name,
    this.radius = 24,
    this.showOnlineDot = false,
  });

  final UserProfile? profile;
  final String? url;

  /// Name used for the initials fallback when no [profile] is available
  /// (e.g. request cards, which only carry display names).
  final String? name;
  final double radius;
  final bool showOnlineDot;

  @override
  Widget build(BuildContext context) {
    final photo = url ?? profile?.photoUrl;
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
      child: Text(
        _initials(),
        style: TextStyle(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSecondaryContainer,
        ),
      ),
    );
    final avatar = (photo == null || photo.isEmpty)
        ? fallback
        : CircleAvatar(
            radius: radius,
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            foregroundImage: CachedNetworkImageProvider(photo),
            onForegroundImageError: (_, __) {},
            child: _initials().isEmpty ? null : Text(_initials()),
          );

    final isOnline = showOnlineDot && (profile?.isOnline ?? false);
    if (!isOnline) return avatar;

    final dotSize = (radius * 0.55).clamp(10.0, 18.0);
    final borderWidth = (radius * 0.1).clamp(1.5, 2.5);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          bottom: 0,
          right: 0,
          child: Container(
            width: dotSize,
            height: dotSize,
            decoration: BoxDecoration(
              color: const Color(0xFF22C55E),
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.surface,
                width: borderWidth,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF22C55E).withValues(alpha: 0.35),
                  blurRadius: 4,
                  spreadRadius: 0.5,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _initials() {
    final source = profile?.name.trim() ?? name?.trim() ?? '';
    if (source.isEmpty) return '?';
    final parts = source.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length > 2 ? 2 : 1).toUpperCase();
    }
    return (parts.first[0] + parts[1][0]).toUpperCase();
  }
}

/// [UserAvatar] framed in a brand-gradient ring with a soft halo — for hero
/// moments (profile header) where the avatar is the focal point of the page.
class GlowAvatar extends StatelessWidget {
  const GlowAvatar({
    super.key,
    this.profile,
    this.url,
    this.radius = 52,
    this.showOnlineDot = false,
  });

  final UserProfile? profile;
  final String? url;
  final double radius;
  final bool showOnlineDot;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        gradient: AppGradients.ring,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x407515D5),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: dark ? AppTheme.darkSurface : Colors.white,
        ),
        child: UserAvatar(
          profile: profile,
          url: url,
          radius: radius,
          showOnlineDot: showOnlineDot,
        ),
      ),
    );
  }
}

class AvailabilityBadge extends StatelessWidget {
  const AvailabilityBadge({super.key, required this.status});

  final AvailabilityStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      AvailabilityStatus.available => (Colors.green, Icons.check_circle),
      AvailabilityStatus.busy => (Colors.orange, Icons.schedule),
      AvailabilityStatus.unavailable => (Colors.grey, Icons.do_not_disturb_on),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(status.label,
              style: TextStyle(
                  fontSize: 11, color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class SkillChip extends StatelessWidget {
  const SkillChip({
    super.key,
    required this.label,
    this.level,
    this.onDeleted,
    this.onTap,
  });

  final String label;
  final SkillLevel? level;
  final VoidCallback? onDeleted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final display = Validators.formatSkillDisplayName(label);
    final chip = InputChip(
      label: Text(level == null ? display : '$display · ${level!.label}'),
      onDeleted: onDeleted,
      onPressed: onTap,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    );
    return chip;
  }
}
