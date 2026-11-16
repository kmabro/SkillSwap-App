import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';

/// Admin → Users: search, block/unblock, promote/demote.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  String _query = '';
  String _filter = 'all';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _blockToggle(UserProfile user) async {
    final admin = ref.read(adminRepositoryProvider);
    try {
      await admin.setUserBlocked(user.uid, !user.isBlocked);
      if (mounted) {
        showAppMessage(context,
            user.isBlocked ? 'Unblocked ${user.name}.' : 'Blocked ${user.name}.');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  Future<void> _roleToggle(UserProfile user, String newRole) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(newRole == 'admin' ? 'Promote to admin?' : 'Demote to user?'),
        content: Text('${user.name} (${user.username}) will become '
            '${newRole == 'admin' ? 'an administrator' : 'a regular user'}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(adminRepositoryProvider).setUserRole(user.uid, newRole);
      if (mounted) showAppMessage(context, 'Role updated.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider).value;
    final users = ref.watch(adminUsersProvider);
    final isSuper = me?.role == 'super_admin';

    return Scaffold(
      appBar: AppBar(title: const Text('Users')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Search by name, @username or email',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _filter == 'all',
                  onSelected: (_) => setState(() => _filter = 'all'),
                ),
                ChoiceChip(
                  label: const Text('Admins'),
                  selected: _filter == 'admins',
                  onSelected: (_) => setState(() => _filter = 'admins'),
                ),
                ChoiceChip(
                  label: const Text('Blocked'),
                  selected: _filter == 'blocked',
                  onSelected: (_) => setState(() => _filter = 'blocked'),
                ),
              ],
            ),
          ),
          Expanded(
            child: users.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(adminUsersProvider)),
              data: (list) {
                Iterable<UserProfile> filtered = list;
                if (_query.isNotEmpty) {
                  filtered = filtered.where((u) =>
                      u.name.toLowerCase().contains(_query) ||
                      u.username.contains(_query) ||
                      u.email.toLowerCase().contains(_query));
                }
                filtered = switch (_filter) {
                  'admins' => filtered.where((u) => u.isAdmin),
                  'blocked' => filtered.where((u) => u.isBlocked),
                  _ => filtered,
                };
                final items = filtered.toList();
                if (items.isEmpty) {
                  return const EmptyState(
                      icon: Icons.search_off, title: 'No users found');
                }
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final user = items[i];
                    return FadeIn(
                      delay: Duration(milliseconds: 30 * (i % 8)),
                      child: ListTile(
                        leading: UserAvatar(profile: user),
                        title: Text(user.name,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            '@${user.username} · ${user.role} · '
                            '${user.receivedRequestCount} requests · '
                            '${user.completedExchanges} completed'
                            '${user.isBlocked ? ' · BLOCKED' : ''}'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) {
                            switch (action) {
                              case 'block':
                                _blockToggle(user);
                              case 'promote' when isSuper:
                                _roleToggle(user, 'admin');
                              case 'demote' when isSuper:
                                _roleToggle(user, 'user');
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'block',
                              child: Text(user.isBlocked
                                  ? 'Unblock account'
                                  : 'Block account'),
                            ),
                            if (isSuper && user.role == 'user')
                              const PopupMenuItem(
                                  value: 'promote', child: Text('Promote to admin')),
                            if (isSuper && user.role == 'admin')
                              const PopupMenuItem(
                                  value: 'demote', child: Text('Demote to user')),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
