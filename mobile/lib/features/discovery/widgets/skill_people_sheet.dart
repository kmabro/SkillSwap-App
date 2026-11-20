import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/logic/user_ranking.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';

/// Bottom sheet listing both the people who OFFER a skill (teachers) and
/// people who WANT to learn it (learners).
Future<void> showSkillPeopleSheet(
  BuildContext context,
  WidgetRef ref,
  Skill skill, {
  String initialKind = 'offered',
}) async {
  final db = ref.read(firebaseBootstrapProvider).firestore;
  final hidden = ref.read(reportedTargetsProvider).value ?? const <String>{};

  // Fetch both teachers and learners in parallel
  final results = await Future.wait([
    db
        .collection('userSkills')
        .where('skillId', isEqualTo: skill.id)
        .where('kind', isEqualTo: 'offered')
        .get(),
    db
        .collection('userSkills')
        .where('skillId', isEqualTo: skill.id)
        .where('kind', isEqualTo: 'wanted')
        .get(),
  ]);

  final offeredLinks = results[0].docs;
  final wantedLinks = results[1].docs;
  final myUid = ref.read(currentUidProvider);

  Future<List<UserProfile>> loadProfiles(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> links) async {
    final list = <UserProfile>[];
    final seen = <String>{};
    for (final link in links) {
      final uid = link.data()['uid'] as String? ?? '';
      if (uid.isEmpty ||
          uid == myUid ||
          hidden.contains(uid) ||
          !seen.add(uid)) {
        continue;
      }
      final doc = await db.collection('users').doc(uid).get();
      if (doc.exists && doc.data()?['isBlocked'] != true) {
        list.add(UserProfile.fromFirestore(doc.id, doc.data()!));
      }
    }
    return UserRanking.sort(list, CommunitySortOption.recommended);
  }

  final teachers = await loadProfiles(offeredLinks);
  final learners = await loadProfiles(wantedLinks);

  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _SkillPeopleSheetDialog(
      skill: skill,
      teachers: teachers,
      learners: learners,
      initialKind: initialKind,
      ref: ref,
    ),
  );
}

/// Backwards-compatible alias for existing calls.
Future<void> showPeopleOfferingSkill(
  BuildContext context,
  WidgetRef ref,
  Skill skill,
) =>
    showSkillPeopleSheet(context, ref, skill, initialKind: 'offered');

class _SkillPeopleSheetDialog extends StatefulWidget {
  const _SkillPeopleSheetDialog({
    required this.skill,
    required this.teachers,
    required this.learners,
    required this.initialKind,
    required this.ref,
  });

  final Skill skill;
  final List<UserProfile> teachers;
  final List<UserProfile> learners;
  final String initialKind;
  final WidgetRef ref;

  @override
  State<_SkillPeopleSheetDialog> createState() =>
      _SkillPeopleSheetDialogState();
}

class _SkillPeopleSheetDialogState extends State<_SkillPeopleSheetDialog> {
  late String _activeTab = widget.initialKind;

  @override
  Widget build(BuildContext context) {
    final isTeachers = _activeTab == 'offered';
    final currentList = isTeachers ? widget.teachers : widget.learners;
    final skillName =
        widget.skill.nameDisplay ?? widget.skill.nameUpper;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          skillName,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.skill.category,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Segmented pill selector: Teachers vs Learners
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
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
                      child: _FilterPill(
                        label: 'Can Teach (${widget.teachers.length})',
                        icon: Icons.school_rounded,
                        isSelected: isTeachers,
                        onTap: () => setState(() => _activeTab = 'offered'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _FilterPill(
                        label: 'Want to Learn (${widget.learners.length})',
                        icon: Icons.lightbulb_rounded,
                        isSelected: !isTeachers,
                        onTap: () => setState(() => _activeTab = 'wanted'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 16),
            Expanded(
              child: currentList.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isTeachers
                                  ? Icons.school_outlined
                                  : Icons.lightbulb_outline,
                              size: 42,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.35),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isTeachers
                                  ? 'Nobody is offering to teach $skillName yet.'
                                  : 'Nobody is looking to learn $skillName yet.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                context.push('/profile/skills');
                              },
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: Text(isTeachers
                                  ? 'Offer to teach this'
                                  : 'Want to learn this'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: currentList.length,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemBuilder: (context, index) {
                        final p = currentList[index];
                        final theme = Theme.of(context);
                        final myUid = widget.ref.read(currentUidProvider);
                        final isMe = p.uid == myUid;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: theme.colorScheme.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () {
                                  Navigator.pop(context);
                                  context.push('/users/${p.uid}');
                                },
                                child: UserAvatar(
                                  profile: p,
                                  radius: 21,
                                  showOnlineDot: !isMe,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    Navigator.pop(context);
                                    context.push('/users/${p.uid}');
                                  },
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              '@${p.username}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: theme
                                                    .colorScheme.onSurface
                                                    .withValues(alpha: 0.6),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(Icons.star_rounded,
                                              size: 13, color: AppTheme.warningColor),
                                          const SizedBox(width: 2),
                                          Text(
                                            p.averageRating != null
                                                ? p.averageRating!
                                                    .toStringAsFixed(1)
                                                : '—',
                                            style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: p.averageRating != null
                                                    ? null
                                                    : AppTheme.warningColor),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (isMe)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'You',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: theme
                                          .colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                )
                              else
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 6),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    backgroundColor: AppTheme.primaryColor,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    context.push('/chat/${p.uid}');
                                  },
                                  icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 14),
                                  label: const Text('Chat',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700)),
                                ),
                            ],
                          ),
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

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppTheme.primaryColor.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : AppTheme.primaryColor,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top offered skills by user count (web homepage "Popular Offered Skills").
final popularSkillsProvider =
    FutureProvider.autoDispose<List<(Skill, int)>>((ref) async {
  final db = ref.watch(firebaseBootstrapProvider).firestore;
  final links = await db
      .collection('userSkills')
      .where('kind', isEqualTo: 'offered')
      .limit(2000)
      .get();
  final counts = <String, int>{};
  for (final d in links.docs) {
    final sid = d.data()['skillId'] as String? ?? '';
    if (sid.isNotEmpty) counts[sid] = (counts[sid] ?? 0) + 1;
  }
  if (counts.isEmpty) return const [];
  final catalog =
      await ref.watch(skillsRepositoryProvider).watchCatalog().first;
  final ranked = catalog
      .map((s) => (s, counts[s.id] ?? 0))
      .where((e) => e.$2 > 0)
      .toList()
    ..sort((a, b) => b.$2.compareTo(a.$2));
  return ranked.take(8).toList();
});

/// "Popular skills" chips for the Home dashboard — tap to see who offers it.
/// Shows a helpful empty state when nothing has been published yet.
class PopularSkillsCard extends ConsumerWidget {
  const PopularSkillsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popular = ref.watch(popularSkillsProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: AppSpacing.page,
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        radius: 22,
        accentGlow: AppTheme.warningColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const ThreeDIconPlate(
                  icon: Icons.local_fire_department_rounded,
                  primaryColor: Color(0xFFFFB547),
                  secondaryColor: Color(0xFFFF6584),
                  size: 32,
                  elevation: 2,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Popular skills',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => context.push('/explore'),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'See all',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(width: 2),
                      Icon(Icons.chevron_right_rounded, size: 17),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            popular.when(
              loading: () => const Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SkeletonBox(width: 110, height: 34, radius: 17),
                  SkeletonBox(width: 130, height: 34, radius: 17),
                  SkeletonBox(width: 96, height: 34, radius: 17),
                ],
              ),
              error: (e, _) => Text(
                'Could not load skills right now.',
                style: theme.textTheme.bodySmall,
              ),
              data: (list) {
                if (list.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      children: [
                        const ThreeDIconPlate(
                          icon: Icons.school_rounded,
                          primaryColor: AppTheme.primaryColor,
                          secondaryColor: AppTheme.secondaryColor,
                          size: 42,
                          elevation: 3,
                        ),
                        const SizedBox(height: 10),
                        Text('No popular skills yet',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            )),
                        const SizedBox(height: 4),
                        Text(
                          'Add a skill you can teach and it will show up here for everyone to find.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/profile/skills'),
                          icon: const Icon(Icons.add_circle_outline, size: 18),
                          label: const Text('Add a skill'),
                        ),
                      ],
                    ),
                  );
                }
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // Top six here; the See all action opens the full
                    // catalog so the card never grows excessively tall.
                    for (final (skill, count) in list.take(6))
                      _PopularSkillChip(
                        skill: skill,
                        count: count,
                        onTap: () =>
                            showPeopleOfferingSkill(context, ref, skill),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A popular skill as a modern 2026 Bento chip: flame icon, skill name, and count badge.
class _PopularSkillChip extends StatelessWidget {
  const _PopularSkillChip({
    required this.skill,
    required this.count,
    required this.onTap,
  });

  final Skill skill;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: isDark
                ? AppTheme.darkSurface.withValues(alpha: 0.6)
                : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : const Color(0x181E1430),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFB547), Color(0xFFFF6584)],
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  size: 13,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                skill.nameDisplay ?? skill.nameUpper,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '+$count',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
