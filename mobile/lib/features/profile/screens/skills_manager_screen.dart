import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/validators.dart';
import '../../../domain/models/skill.dart';
import '../../../services/repository_providers.dart';

/// Manage offered/wanted skills (max 10 per list, web parity).
class SkillsManagerScreen extends ConsumerStatefulWidget {
  const SkillsManagerScreen({super.key, this.initialIndex = 0});

  final int initialIndex;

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
    String? category;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final theme = Theme.of(sheetContext);
          return Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      kind == SkillKind.offered
                          ? Icons.school_rounded
                          : Icons.lightbulb_rounded,
                      color: kind == SkillKind.offered
                          ? AppTheme.primaryColor
                          : const Color(0xFF00C49F),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        kind == SkillKind.offered
                            ? 'Add skill you can teach'
                            : 'Add skill you want to learn',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Skill name',
                    hintText: 'e.g. Python, Flutter, Web Development',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    helperText: '2–80 characters',
                  ),
                ),
                const SizedBox(height: 14),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Proficiency level',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<SkillLevel>(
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
                  ),
                ),
                const SizedBox(height: 14),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: category,
                      hint: Text(
                        'Select a category',
                        style: TextStyle(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.5),
                        ),
                      ),
                      isExpanded: true,
                      items: [
                        for (final c in AppConstants.skillCategories)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) {
                        if (v != null) setSheetState(() => category = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    final skillName = name.text.trim();
                    if (skillName.isEmpty) {
                      showAppMessage(sheetContext, 'Please enter a skill name.');
                      return;
                    }
                    if (category == null || category!.isEmpty) {
                      showAppMessage(
                          sheetContext, 'Please select a category for this skill.');
                      return;
                    }
                    Navigator.pop(sheetContext, true);
                  },
                  child: const Text(
                    'Save Skill',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (confirmed != true) return;
    if (category == null || category!.isEmpty) return;

    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    try {
      final formattedName = Validators.formatSkillDisplayName(name.text.trim());
      await ref.read(skillsRepositoryProvider).addSkill(
            uid: uid,
            skillName: formattedName.isNotEmpty ? formattedName : name.text.trim(),
            kind: kind,
            level: level,
            category: category!,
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
        content: Text('Remove "${skill.displayLabel}" from your '
            '${skill.kind == SkillKind.offered ? 'teaching' : 'learning'} list?'),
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
            child: const Text('Remove'),
          ),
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
      if (mounted) showAppMessage(context, 'Skill removed.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  Widget _levelBadge(SkillLevel level) {
    Color color;
    switch (level) {
      case SkillLevel.beginner:
        color = const Color(0xFF3B82F6);
        break;
      case SkillLevel.intermediate:
        color = AppTheme.primaryColor;
        break;
      case SkillLevel.expert:
        color = const Color(0xFF10B981);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        level.label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skills = ref.watch(mySkillsProvider);
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialIndex.clamp(0, 1),
      child: Builder(
        builder: (context) {
          final tabController = DefaultTabController.of(context);
          return AnimatedBuilder(
            animation: tabController,
            builder: (context, _) {
              final teaching = tabController.index == 0;
              final kind = teaching ? SkillKind.offered : SkillKind.wanted;
              return Scaffold(
                appBar: AppBar(
                  title: const Text('My Skills'),
                ),
                floatingActionButton: FloatingActionButton.extended(
                  heroTag: 'add-skill',
                  onPressed: () => _add(kind),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(teaching ? 'Add Offered Skill' : 'Add Wanted Skill'),
                ),
                body: MeshAtmosphere(
                  child: skills.when(
                    loading: () => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    error: (e, _) => ErrorView(error: e),
                    data: (list) {
                      final offered = list
                          .where((s) => s.kind == SkillKind.offered)
                          .toList();
                      final wanted = list
                          .where((s) => s.kind == SkillKind.wanted)
                          .toList();
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? AppTheme.darkSurface
                                    : Colors.black.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _SkillTabPill(
                                      label: 'Skills I Offer',
                                      icon: Icons.school_rounded,
                                      count: offered.length,
                                      isSelected: teaching,
                                      onTap: () => tabController.animateTo(0),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: _SkillTabPill(
                                      label: 'Skills I Want',
                                      icon: Icons.lightbulb_rounded,
                                      count: wanted.length,
                                      isSelected: !teaching,
                                      onTap: () => tabController.animateTo(1),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: TabBarView(
                              children: [
                                _buildSkillList(SkillKind.offered, offered),
                                _buildSkillList(SkillKind.wanted, wanted),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildSkillList(SkillKind kind, List<UserSkill> skills) {
    if (skills.isEmpty) {
      return Center(
        child: EmptyState(
          icon: kind == SkillKind.offered
              ? Icons.handshake_outlined
              : Icons.lightbulb_outline,
          title: kind == SkillKind.offered
              ? 'No offered skills yet'
              : 'No wanted skills yet',
          message: kind == SkillKind.offered
              ? 'Add skills you can share to get matched with peers who want to learn.'
              : 'Add skills you want to learn to discover swap partners.',
          action: FilledButton.icon(
            onPressed: () => _add(kind),
            icon: const Icon(Icons.add_rounded),
            label: Text(kind == SkillKind.offered
                ? 'Add Offered Skill'
                : 'Add Wanted Skill'),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final isOffered = kind == SkillKind.offered;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 80),
      children: [
        // Capacity indicator banner
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Text(
                '${skills.length} of ${AppConstants.maxSkillsPerList} skills added',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                ),
              ),
              const Spacer(),
              if (skills.length < AppConstants.maxSkillsPerList)
                Text(
                  '${AppConstants.maxSkillsPerList - skills.length} slots left',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
            ],
          ),
        ),
        for (final skill in skills)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: BentoCard(
              padding: const EdgeInsets.all(14),
              radius: 18,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: (isOffered
                              ? AppTheme.primaryColor
                              : const Color(0xFF00C49F))
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isOffered
                          ? Icons.school_rounded
                          : Icons.lightbulb_rounded,
                      color: isOffered
                          ? AppTheme.primaryColor
                          : const Color(0xFF00C49F),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          skill.displayLabel,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            _levelBadge(skill.level),
                            const SizedBox(width: 8),
                            Text(
                              skill.category,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.6),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove skill',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: theme.colorScheme.error.withValues(alpha: 0.75),
                      size: 22,
                    ),
                    onPressed: () => _remove(skill),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SkillTabPill extends StatelessWidget {
  const _SkillTabPill({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    this.count = 0,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.surface
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isSelected ? AppTheme.primaryColor : Colors.grey,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? Theme.of(context).colorScheme.onSurface
                      : Colors.grey,
                ),
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor
                      : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : Colors.grey.shade700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
