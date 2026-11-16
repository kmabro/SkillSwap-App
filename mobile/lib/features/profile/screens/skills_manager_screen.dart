import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/skill.dart';
import '../../../services/repository_providers.dart';

/// Manage offered/wanted skills (max 10 per list, web parity).
class SkillsManagerScreen extends ConsumerStatefulWidget {
  const SkillsManagerScreen({super.key});

  @override
  ConsumerState<SkillsManagerScreen> createState() =>
      _SkillsManagerScreenState();
}

class _SkillsManagerScreenState extends ConsumerState<SkillsManagerScreen> {
  Future<void> _add(SkillKind kind) async {
    final name = TextEditingController();
    var level = kind == SkillKind.offered
        ? SkillLevel.intermediate
        : SkillLevel.beginner;
    var category = 'Other';

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(kind == SkillKind.offered
                  ? 'Add a skill you can teach'
                  : 'Add a skill you want to learn'),
              const SizedBox(height: 12),
              TextField(
                controller: name,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Skill name',
                  helperText: '2–80 characters',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButton<SkillLevel>(
                value: level,
                isExpanded: true,
                items: [
                  for (final l in SkillLevel.values)
                    DropdownMenuItem(value: l, child: Text(l.label)),
                ],
                onChanged: (v) {
                  if (v != null) setSheetState(() => level = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButton<String>(
                value: category,
                isExpanded: true,
                items: [
                  for (final c in AppConstants.skillCategories)
                    DropdownMenuItem(value: c, child: Text(c)),
                ],
                onChanged: (v) {
                  if (v != null) setSheetState(() => category = v);
                },
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, true),
                child: const Text('Add skill'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) return;

    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    try {
      await ref.read(skillsRepositoryProvider).addSkill(
            uid: uid,
            skillName: name.text,
            kind: kind,
            level: level,
            category: category,
          );
      if (mounted) showAppMessage(context, 'Skill added.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  Future<void> _remove(UserSkill skill) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove skill?'),
        content: Text('Remove ${skill.skillNameUpper} from your '
            '${skill.kind.value} list?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(skillsRepositoryProvider).removeSkill(
            uid: uid,
            skillId: skill.skillId,
            kind: skill.kind,
          );
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final skills = ref.watch(mySkillsProvider);
    return DefaultTabController(
      length: 2,
      child: Builder(
        builder: (context) {
          // One Add button that follows the active tab — labelled so it's
          // obvious which list it appends to.
          final tabController = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: tabController,
            builder: (context, _) {
              final teaching = tabController.index == 0;
              return Scaffold(
                appBar: AppBar(
                  title: const Text('My skills'),
                  bottom: const TabBar(tabs: [
                    Tab(text: 'I can teach'),
                    Tab(text: 'I want to learn'),
                  ]),
                ),
                floatingActionButton: FloatingActionButton.extended(
                  heroTag: 'add-skill',
                  onPressed: () =>
                      _add(teaching ? SkillKind.offered : SkillKind.wanted),
                  icon: const Icon(Icons.add),
                  label: Text(teaching ? 'Teach a skill' : 'Learn a skill'),
                ),
                body: skills.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('$e')),
                  data: (list) => TabBarView(
                    children: [
                      _list(list.where((s) => s.kind == SkillKind.offered)),
                      _list(list.where((s) => s.kind == SkillKind.wanted)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _list(Iterable<UserSkill> skills) {
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
              '${skills.length}/${AppConstants.maxSkillsPerList} skills'),
        ),
        for (final skill in skills)
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: Text(skill.skillNameUpper),
            subtitle: Text('${skill.level.label} · ${skill.category}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _remove(skill),
            ),
          ),
      ],
    );
  }
}
