import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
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
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminStatsProvider);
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
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminStatsProvider);
      if (mounted) showAppMessage(context, 'Role updated.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  Future<void> _deleteUser(UserProfile user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Delete Account?'),
          ],
        ),
        content: Text(
          'Permanently delete user @${user.username} (${user.name})?\n\n'
          'This action is irreversible and immediately wipes their profile, '
          'listed skills, exchange requests, and claims.',
          style: const TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(adminRepositoryProvider).deleteUserAccount(user.uid);
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminStatsProvider);
      if (mounted) {
        showAppMessage(context, 'User @${user.username} deleted permanently.');
      }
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
      appBar: AppBar(title: const Text('Users & Accounts')),
      body: MeshAtmosphere(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: BentoCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                radius: 16,
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Search by name, @username or email...',
                    prefixIcon: Icon(Icons.search_rounded, color: AppTheme.primaryColor),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter == 'all',
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Admins'),
                    selected: _filter == 'admins',
                    onSelected: (_) => setState(() => _filter = 'admins'),
                  ),
                  const SizedBox(width: 8),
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
                      icon: Icons.search_off_rounded,
                      title: 'No users found',
                      message: 'Try adjusting your search query or filter chip.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final user = items[i];
                      return FadeIn(
                        delay: Duration(milliseconds: 25 * (i % 8)),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BentoCard(
                            padding: const EdgeInsets.all(14),
                            radius: 16,
                            child: Row(
                              children: [
                                UserAvatar(profile: user, radius: 22),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              user.name,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14.5,
                                              ),
                                            ),
                                          ),
                                          if (user.isAdmin) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF7C3AED)
                                                    .withValues(alpha: 0.15),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'ADMIN',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF7C3AED),
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (user.isBlocked) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 6, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: Colors.red
                                                    .withValues(alpha: 0.15),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'BLOCKED',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.red,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '@${user.username} · ${user.email}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: 0.6),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${user.receivedRequestCount} requests · ${user.completedExchanges} swaps completed',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert_rounded),
                                  onSelected: (action) {
                                    switch (action) {
                                      case 'block':
                                        _blockToggle(user);
                                      case 'promote' when isSuper:
                                        _roleToggle(user, 'admin');
                                      case 'demote' when isSuper:
                                        _roleToggle(user, 'user');
                                      case 'delete':
                                        _deleteUser(user);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    PopupMenuItem(
                                      value: 'block',
                                      child: Row(
                                        children: [
                                          Icon(
                                            user.isBlocked
                                                ? Icons.lock_open_rounded
                                                : Icons.block_rounded,
                                            size: 18,
                                            color: user.isBlocked
                                                ? Colors.green
                                                : Colors.redAccent,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(user.isBlocked
                                              ? 'Unblock account'
                                              : 'Block account'),
                                        ],
                                      ),
                                    ),
                                    if (isSuper && user.role == 'user')
                                      const PopupMenuItem(
                                        value: 'promote',
                                        child: Row(
                                          children: [
                                            Icon(Icons.shield_rounded,
                                                size: 18,
                                                color: Color(0xFF7C3AED)),
                                            SizedBox(width: 10),
                                            Text('Promote to admin'),
                                          ],
                                        ),
                                      ),
                                    if (isSuper && user.role == 'admin')
                                      const PopupMenuItem(
                                        value: 'demote',
                                        child: Row(
                                          children: [
                                            Icon(Icons.person_rounded,
                                                size: 18, color: Colors.grey),
                                            SizedBox(width: 10),
                                            Text('Demote to user'),
                                          ],
                                        ),
                                      ),
                                    if (user.role != 'super_admin')
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Row(
                                          children: [
                                            Icon(Icons.delete_forever_rounded,
                                                size: 18, color: Colors.red),
                                            SizedBox(width: 10),
                                            Text(
                                              'Delete account',
                                              style: TextStyle(
                                                color: Colors.red,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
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
      ),
    );
  }
}
