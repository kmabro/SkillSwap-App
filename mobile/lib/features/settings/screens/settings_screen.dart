import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../services/notifications/notification_prefs.dart';
import '../../../services/repository_providers.dart';
import '../../auth/controllers/auth_controller.dart';
import '../../profile/widgets/saved_people.dart';
import '../widgets/blocked_users_sheet.dart';
import '../widgets/change_password_dialog.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _deleting = false;

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Log out?'),
        content: const Text('Are you sure you want to log out of SkillSwap?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await ref.read(authControllerProvider.notifier).logout();
    if (mounted) context.go('/welcome');
  }

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently removes your profile, skills, requests, '
              'messages, and reviews. Enter your password to confirm.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete forever'),
          ),
        ],
      ),
    );
    if (confirmed != true || controller.text.isEmpty) return;

    setState(() => _deleting = true);
    final ok = await ref
        .read(authControllerProvider.notifier)
        .deleteAccount(controller.text);
    if (!mounted) return;
    setState(() => _deleting = false);
    if (ok) {
      context.go('/welcome');
    } else {
      showAppError(
        context,
        ref.read(authControllerProvider).error ?? 'Failed to delete account.',
      );
    }
  }

  void _showAppearanceSheet() {
    final current = ref.read(themeModeProvider);
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Appearance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 14),
                _AppearanceOptionTile(
                  icon: Icons.light_mode_outlined,
                  title: 'Light mode',
                  selected: current == ThemeMode.light,
                  onTap: () {
                    ref.read(themeModeProvider.notifier).set(ThemeMode.light);
                    Navigator.pop(ctx);
                  },
                ),
                const SizedBox(height: 6),
                _AppearanceOptionTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Dark mode',
                  selected: current == ThemeMode.dark,
                  onTap: () {
                    ref.read(themeModeProvider.notifier).set(ThemeMode.dark);
                    Navigator.pop(ctx);
                  },
                ),
                const SizedBox(height: 6),
                _AppearanceOptionTile(
                  icon: Icons.brightness_auto_outlined,
                  title: 'Follow system',
                  selected: current == ThemeMode.system,
                  onTap: () {
                    ref.read(themeModeProvider.notifier).set(ThemeMode.system);
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAboutDialog() {
    final theme = Theme.of(context);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF7C3AED), Color(0xFF9333EA)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.swap_horiz_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'SkillSwap',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Skill exchange, not money',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'SkillSwap connects people who want to share their skills and learn from one another. Teach what you know, learn what you want — purely peer-to-peer with zero financial costs.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Got it',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authStateProvider).value;
    final me = ref.watch(meProvider).value;
    final themeMode = ref.watch(themeModeProvider);
    final mutedNotifs = ref.watch(notificationPrefsProvider);
    final chatNotifsEnabled = ref.watch(chatNotifPrefProvider);
    final blockedAsync = ref.watch(blockedUsersProvider);
    final blockedCount = blockedAsync.value?.length ?? 0;
    final savedProfiles = ref.watch(savedProfilesProvider);
    final savedCount = savedProfiles.value?.length ?? 0;

    final themeLabel = switch (themeMode) {
      ThemeMode.light => 'Light',
      ThemeMode.dark => 'Dark',
      ThemeMode.system => 'Follow system',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: MeshAtmosphere(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // --------------------------------------------- User Profile Header
            _SectionContainer(
              child: InkWell(
                onTap: () => context.push('/profile/edit'),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      UserAvatar(
                        profile: me,
                        name: me?.name ?? auth?.email ?? 'User',
                        radius: 26,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              me?.name ?? 'SkillSwap Member',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            if (me?.username.isNotEmpty == true) ...[
                              const SizedBox(height: 2),
                              Text(
                                '@${me!.username}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              auth?.email ?? '',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color:
                            theme.colorScheme.onSurface.withValues(alpha: 0.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // --------------------------------------------- Account & Security
            const _SectionHeader(title: 'Account & Security'),
            _SectionContainer(
              child: Column(
                children: [
                  _SettingsActionTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'Change password',
                    subtitle: 'Update your account password',
                    onTap: () => showChangePasswordDialog(context),
                  ),
                  const Divider(height: 1, indent: 56),
                  _SettingsActionTile(
                    icon: Icons.bookmark_border_rounded,
                    title: 'Saved peers',
                    subtitle: savedCount > 0
                        ? '$savedCount peer${savedCount == 1 ? '' : 's'} bookmarked'
                        : 'Profiles you bookmarked for later',
                    trailing: savedCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$savedCount',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          )
                        : null,
                    onTap: () => showSavedPeopleSheet(context, ref),
                  ),
                  const Divider(height: 1, indent: 56),
                  _SettingsActionTile(
                    icon: Icons.block_outlined,
                    title: 'Blocked users',
                    subtitle: blockedCount > 0
                        ? '$blockedCount user${blockedCount == 1 ? '' : 's'} blocked'
                        : 'Manage blocked peers',
                    trailing: blockedCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.error
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$blockedCount',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.error,
                              ),
                            ),
                          )
                        : null,
                    onTap: () => showBlockedUsersSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --------------------------------------------- Preferences
            const _SectionHeader(title: 'Preferences'),
            _SectionContainer(
              child: Column(
                children: [
                  _SettingsActionTile(
                    icon: Icons.palette_outlined,
                    title: 'Appearance',
                    subtitle: themeLabel,
                    onTap: _showAppearanceSheet,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --------------------------------------------- Notifications
            const _SectionHeader(title: 'Notifications'),
            _SectionContainer(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _IconPlate(
                      icon: Icons.chat_bubble_outline_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Direct chat messages',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Alerts when peers send you messages',
                        style: TextStyle(fontSize: 11.5)),
                    value: chatNotifsEnabled,
                    onChanged: (_) =>
                        ref.read(chatNotifPrefProvider.notifier).toggle(),
                  ),
                  const Divider(height: 1, indent: 56),
                  SwitchListTile(
                    secondary: _IconPlate(
                      icon: Icons.swap_horiz_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Exchange requests',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('When someone proposes a skill swap',
                        style: TextStyle(fontSize: 11.5)),
                    value: !mutedNotifs.contains(NotificationType.request),
                    onChanged: (_) => ref
                        .read(notificationPrefsProvider.notifier)
                        .toggle(NotificationType.request),
                  ),
                  const Divider(height: 1, indent: 56),
                  SwitchListTile(
                    secondary: _IconPlate(
                      icon: Icons.check_circle_outline_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Completions',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('When a skill exchange is completed',
                        style: TextStyle(fontSize: 11.5)),
                    value: !mutedNotifs
                        .contains(NotificationType.completionConfirmation),
                    onChanged: (_) => ref
                        .read(notificationPrefsProvider.notifier)
                        .toggle(NotificationType.completionConfirmation),
                  ),
                  const Divider(height: 1, indent: 56),
                  SwitchListTile(
                    secondary: _IconPlate(
                      icon: Icons.star_outline_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('New reviews',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('When a peer rates your session',
                        style: TextStyle(fontSize: 11.5)),
                    value: !mutedNotifs.contains(NotificationType.rating),
                    onChanged: (_) => ref
                        .read(notificationPrefsProvider.notifier)
                        .toggle(NotificationType.rating),
                  ),
                  const Divider(height: 1, indent: 56),
                  SwitchListTile(
                    secondary: _IconPlate(
                      icon: Icons.campaign_rounded,
                      color: theme.colorScheme.primary,
                    ),
                    title: const Text('Platform announcements',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Updates, maintenance, and platform news',
                        style: TextStyle(fontSize: 11.5)),
                    value: !mutedNotifs.contains(NotificationType.announcement),
                    onChanged: (_) => ref
                        .read(notificationPrefsProvider.notifier)
                        .toggle(NotificationType.announcement),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --------------------------------------------- About & Admin
            const _SectionHeader(title: 'About & Support'),
            _SectionContainer(
              child: Column(
                children: [
                  _SettingsActionTile(
                    icon: Icons.info_outline_rounded,
                    title: 'About SkillSwap',
                    subtitle: 'Skill exchange, not money',
                    onTap: _showAboutDialog,
                  ),
                  if (me?.isAdmin == true) ...[
                    const Divider(height: 1, indent: 56),
                    _SettingsActionTile(
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Admin dashboard',
                      subtitle: 'Users, reports, skills & moderation',
                      onTap: () => context.go('/admin'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // --------------------------------------------- Danger Zone
            const _SectionHeader(title: 'Account Actions'),
            _SectionContainer(
              child: Column(
                children: [
                  _SettingsActionTile(
                    icon: Icons.logout_rounded,
                    title: 'Log out',
                    subtitle: 'Sign out of your account on this device',
                    onTap: _confirmLogout,
                  ),
                  const Divider(height: 1, indent: 56),
                  _SettingsActionTile(
                    icon: Icons.delete_forever_rounded,
                    iconColor: theme.colorScheme.error,
                    title: 'Delete account',
                    titleColor: theme.colorScheme.error,
                    subtitle: _deleting
                        ? 'Deleting account…'
                        : 'Permanently remove your account & data',
                    onTap: _deleting ? null : _deleteAccount,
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SectionContainer extends StatelessWidget {
  const _SectionContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _IconPlate extends StatelessWidget {
  const _IconPlate({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class _SettingsActionTile extends StatelessWidget {
  const _SettingsActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.iconColor,
    this.titleColor,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? iconColor;
  final Color? titleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor = iconColor ?? theme.colorScheme.primary;

    return ListTile(
      leading: _IconPlate(icon: icon, color: effectiveColor),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: titleColor,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            )
          : null,
      trailing: trailing ??
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
      onTap: onTap,
    );
  }
}

class _AppearanceOptionTile extends StatelessWidget {
  const _AppearanceOptionTile({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.3)
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
          ],
        ),
      ),
    );
  }
}
