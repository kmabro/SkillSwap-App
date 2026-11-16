import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';

/// Admin → Skills: restrict (block) or restore skills platform-wide.
class AdminSkillsScreen extends ConsumerStatefulWidget {
  const AdminSkillsScreen({super.key});

  @override
  ConsumerState<AdminSkillsScreen> createState() => _AdminSkillsScreenState();
}

class _AdminSkillsScreenState extends ConsumerState<AdminSkillsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final skills = ref.watch(adminSkillsProvider);
    final repo = ref.watch(adminRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Skills moderation')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Search skills',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toUpperCase()),
            ),
          ),
          Expanded(
            child: skills.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                  error: e,
                  onRetry: () => ref.invalidate(adminSkillsProvider)),
              data: (list) {
                final filtered = _query.isEmpty
                    ? list
                    : list
                        .where((s) => s.nameUpper.contains(_query))
                        .toList();
                if (filtered.isEmpty) {
                  return const EmptyState(
                      icon: Icons.school_outlined, title: 'No skills found');
                }
                return ListView.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final skill = filtered[i];
                    return FadeIn(
                      delay: Duration(milliseconds: 25 * (i % 8)),
                      child: ListTile(
                        leading: Icon(
                          skill.isActive
                              ? Icons.check_circle_outline
                              : Icons.block_outlined,
                          color: skill.isActive
                              ? Theme.of(context).colorScheme.primary
                              : Colors.redAccent,
                        ),
                        title: Text(skill.nameDisplay ?? skill.nameUpper),
                        subtitle: Text(skill.category),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            switch (action) {
                              case 'toggle':
                                try {
                                  await repo.setSkillStatus(skill.id,
                                      skill.isActive ? 'blocked' : 'active');
                                } catch (e) {
                                  if (context.mounted) showAppError(context, e);
                                }
                              case 'feature':
                                try {
                                  await _toggleFeatured(
                                      skill.nameUpper, ref);
                                  if (context.mounted) {
                                    showAppMessage(context,
                                        'Featured list updated.');
                                  }
                                } catch (e) {
                                  if (context.mounted) showAppError(context, e);
                                }
                              case 'delete':
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (d) => AlertDialog(
                                    title: const Text('Delete skill?'),
                                    content: Text(
                                        '"${skill.nameDisplay ?? skill.nameUpper}" will be '
                                        'removed from the catalog and detached from '
                                        'every user. Past requests keep their '
                                        'recorded skill names.'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(d, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  Colors.redAccent),
                                          onPressed: () =>
                                              Navigator.pop(d, true),
                                          child: const Text('Delete')),
                                    ],
                                  ),
                                );
                                if (confirmed != true) return;
                                try {
                                  await repo.deleteSkill(skill.id);
                                  if (context.mounted) {
                                    showAppMessage(context, 'Skill deleted.');
                                  }
                                } catch (e) {
                                  if (context.mounted) showAppError(context, e);
                                }
                            }
                          },
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'toggle',
                              child: Text(skill.isActive
                                  ? 'Block skill'
                                  : 'Unblock skill'),
                            ),
                            const PopupMenuItem(
                              value: 'feature',
                              child: Text('Pin / unpin from demand radar'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete skill'),
                            ),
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

/// Adds or removes a skill from the admin-featured set shown on the demand
/// radar (`platformSettings/featuredSkills.ids`).
Future<void> _toggleFeatured(String nameUpper, WidgetRef ref) async {
  final db = ref.read(firebaseBootstrapProvider).firestore;
  final docRef = db.collection('platformSettings').doc('featuredSkills');
  await db.runTransaction((tx) async {
    final snap = await tx.get(docRef);
    final ids = {
      if (snap.data()?['ids'] is List)
        for (final v in snap.data()!['ids'] as List) v.toString(),
    };
    ids.contains(nameUpper) ? ids.remove(nameUpper) : ids.add(nameUpper);
    tx.set(docRef, {'ids': ids.toList()}, SetOptions(merge: true));
  });
}
