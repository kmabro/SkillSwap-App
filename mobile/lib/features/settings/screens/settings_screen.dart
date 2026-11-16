import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../domain/enums.dart';
import '../../../services/notifications/notification_prefs.dart';
import '../../../services/repository_providers.dart';
import '../../auth/controllers/auth_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _deleting = false;

  Future<void> _deleteAccount() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'This permanently removes your profile, skills, requests, '
                'messages and reviews. Enter your password to confirm.'),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete forever')),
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
          context, ref.read(authControllerProvider).error ?? 'Failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Signed in as'),
            subtitle: Text(auth?.email ?? ''),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('Appearance'),
            subtitle: Text(switch (ref.watch(themeModeProvider)) {
              ThemeMode.light => 'Light',
              ThemeMode.dark => 'Dark',
              ThemeMode.system => 'Follow system',
            }),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => ref.read(themeModeProvider.notifier).cycle(),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('Notifications',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          Consumer(builder: (context, ref, _) {
            final muted = ref.watch(notificationPrefsProvider);
            return Column(
              children: [
                for (final (type, label) in const [
                  (NotificationType.request, 'Exchange requests'),
                  (NotificationType.completionConfirmation, 'Completions'),
                  (NotificationType.rating, 'New reviews'),
                  (NotificationType.newMatch, 'New-match alerts'),
                ])
                  SwitchListTile(
                    dense: true,
                    title: Text(label, style: const TextStyle(fontSize: 14)),
                    subtitle: muted.contains(type)
                        ? const Text('Muted', style: TextStyle(fontSize: 11))
                        : null,
                    value: !muted.contains(type),
                    onChanged: (_) => ref
                        .read(notificationPrefsProvider.notifier)
                        .toggle(type),
                  ),
              ],
            );
          }),
          const Divider(),
          if ((ref.watch(meProvider).value?.role ?? 'user') != 'user')
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Admin dashboard'),
              subtitle: const Text('Users, reports, skills, sessions'),
              onTap: () => context.go('/admin'),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go('/welcome');
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.redAccent),
            title: const Text('Delete account',
                style: TextStyle(color: Colors.redAccent)),
            subtitle: _deleting ? const Text('Deleting…') : null,
            onTap: _deleting ? null : _deleteAccount,
          ),
          const AboutListTile(
            icon: Icon(Icons.info_outline),
            applicationName: 'SkillSwap',
            applicationVersion: '0.1.0',
            applicationLegalese: 'Skill exchange without money.',
          ),
        ],
      ),
    );
  }
}
