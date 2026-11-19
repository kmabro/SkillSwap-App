import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../services/repository_providers.dart';

/// Admin → Skills: restrict (block), restore, or delete skills platform-wide.
class AdminSkillsScreen extends ConsumerStatefulWidget {
  const AdminSkillsScreen({super.key});

  @override
  ConsumerState<AdminSkillsScreen> createState() => _AdminSkillsScreenState();
}

class _AdminSkillsScreenState extends ConsumerState<AdminSkillsScreen> {
  String _query = '';
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final skills = ref.watch(adminSkillsProvider);
    final repo = ref.watch(adminRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Skills Moderation')),
      body: MeshAtmosphere(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: BentoCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                radius: 16,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search skills by name...',
                    prefixIcon: Icon(Icons.search_rounded, color: AppTheme.primaryColor),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v.trim().toUpperCase()),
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
                    label: const Text('Active'),
                    selected: _filter == 'active',
                    onSelected: (_) => setState(() => _filter = 'active'),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('Restricted'),
                    selected: _filter == 'blocked',
                    onSelected: (_) => setState(() => _filter = 'blocked'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: skills.when(
                loading: () => const LoadingView(),
                error: (e, _) => ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(adminSkillsProvider)),
                data: (list) {
                  var filtered = list;
                  if (_query.isNotEmpty) {
                    filtered = filtered
                        .where((s) => s.nameUpper.contains(_query) ||
                            s.category.toUpperCase().contains(_query))
                        .toList();
                  }
                  if (_filter == 'active') {
                    filtered = filtered.where((s) => s.isActive).toList();
                  } else if (_filter == 'blocked') {
                    filtered = filtered.where((s) => !s.isActive).toList();
                  }

                  if (filtered.isEmpty) {
                    return const EmptyState(
                      icon: Icons.school_outlined,
                      title: 'No skills found',
                      message: 'No skills match your current search or filter.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final skill = filtered[i];
                      return FadeIn(
                        delay: Duration(milliseconds: 25 * (i % 8)),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: BentoCard(
                            padding: const EdgeInsets.all(14),
                            radius: 16,
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: (skill.isActive
                                            ? AppTheme.primaryColor
                                            : Colors.redAccent)
                                        .withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    skill.isActive
                                        ? Icons.school_rounded
                                        : Icons.block_rounded,
                                    color: skill.isActive
                                        ? AppTheme.primaryColor
                                        : Colors.redAccent,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        skill.nameDisplay ?? skill.nameUpper,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: (skill.isActive
                                                      ? Colors.green
                                                      : Colors.red)
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              skill.isActive
                                                  ? 'ACTIVE'
                                                  : 'RESTRICTED',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: skill.isActive
                                                    ? Colors.green.shade800
                                                    : Colors.red.shade800,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Flexible(
                                            child: Text(
                                              skill.category,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                    .withValues(alpha: 0.6),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert_rounded),
                                  onSelected: (action) async {
                                    switch (action) {
                                      case 'toggle':
                                        try {
                                          await repo.setSkillStatus(skill.id,
                                              skill.isActive ? 'blocked' : 'active');
                                          ref.invalidate(adminSkillsProvider);
                                          if (context.mounted) {
                                            showAppMessage(
                                              context,
                                              skill.isActive
                                                  ? 'Skill restricted.'
                                                  : 'Skill activated.',
                                            );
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
                                          ref.invalidate(adminSkillsProvider);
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
                                      child: Row(
                                        children: [
                                          Icon(
                                            skill.isActive
                                                ? Icons.block_rounded
                                                : Icons.check_circle_outline_rounded,
                                            size: 18,
                                            color: skill.isActive
                                                ? Colors.redAccent
                                                : Colors.green,
                                          ),
                                          const SizedBox(width: 10),
                                          Text(skill.isActive
                                              ? 'Restrict skill'
                                              : 'Activate skill'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(Icons.delete_outline_rounded,
                                              size: 18, color: Colors.redAccent),
                                          SizedBox(width: 10),
                                          Text('Delete skill',
                                              style: TextStyle(color: Colors.redAccent)),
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
