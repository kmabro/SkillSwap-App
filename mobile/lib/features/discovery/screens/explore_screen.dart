import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';
import '../widgets/skill_people_sheet.dart';
import '../widgets/vouch_badge.dart';

/// Explore: Discover skills to learn (teachers), skills in demand (learners),
/// and people across the platform with unified search and intuitive category filters.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  Timer? _searchDebounce;
  List<Skill> _skillResults = [];
  List<UserProfile> _peopleResults = [];
  var _searching = false;

  /// 'all' | 'offered' (teachers) | 'wanted' (learners)
  String _activeKind = 'all';

  /// Selected category filter (null = All categories)
  String? _selectedCategory;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    if (_search.text.trim().isEmpty) {
      _runSearch();
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.isEmpty) {
      setState(() {
        _skillResults = [];
        _peopleResults = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    final skills =
        await ref.read(skillsRepositoryProvider).searchCatalog(query);
    final db = ref.read(firebaseBootstrapProvider).firestore;
    final myUid = ref.read(currentUidProvider);

    // People search by username and name prefix
    final lower = query.toLowerCase();
    final variants = {
      lower,
      query,
      if (lower.isNotEmpty)
        lower.substring(0, 1).toUpperCase() + lower.substring(1),
    };
    final found = <String, UserProfile>{};
    for (final v in variants) {
      final snap = await db
          .collection('users')
          .where('username', isGreaterThanOrEqualTo: v)
          .where('username', isLessThanOrEqualTo: '$v\uf8ff')
          .limit(20)
          .get();
      final snapByName = await db
          .collection('users')
          .where('name', isGreaterThanOrEqualTo: v)
          .where('name', isLessThanOrEqualTo: '$v\uf8ff')
          .limit(20)
          .get();
      for (final d in [...snap.docs, ...snapByName.docs]) {
        final profile = UserProfile.fromFirestore(d.id, d.data());
        if (profile.uid != myUid && profile.isBlocked != true) {
          found[profile.uid] = profile;
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _skillResults = skills;
      _peopleResults = found.values.take(20).toList();
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(catalogProvider);
    final hidden = ref.watch(reportedTargetsProvider).value ?? const <String>{};
    final people =
        _peopleResults.where((p) => !hidden.contains(p.uid)).toList();
    final isQuerying = _search.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore Skills & People'),
      ),
      body: MeshAtmosphere(
        child: Column(
          children: [
            // Sticky Search & Filter Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: BentoCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                radius: 18,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => _onSearchChanged(),
                  decoration: InputDecoration(
                    hintText: 'Search skills, categories, or @username...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: AppTheme.primaryColor),
                    suffixIcon: _search.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 20),
                            onPressed: () {
                              _search.clear();
                              _runSearch();
                            },
                          )
                        : null,
                  ),
                  onSubmitted: (_) => _runSearch(),
                ),
              ),
            ),

            // Mode Selector: All Skills | Teachers (Offered) | Learners (Wanted)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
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
                      child: _ModePill(
                        label: 'All Skills',
                        icon: Icons.apps_rounded,
                        isSelected: _activeKind == 'all',
                        onTap: () => setState(() => _activeKind = 'all'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ModePill(
                        label: 'Teachers',
                        icon: Icons.school_rounded,
                        isSelected: _activeKind == 'offered',
                        onTap: () => setState(() => _activeKind = 'offered'),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _ModePill(
                        label: 'Learners',
                        icon: Icons.lightbulb_rounded,
                        isSelected: _activeKind == 'wanted',
                        onTap: () => setState(() => _activeKind = 'wanted'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Main Body: Search Results OR Catalog Explorer
            Expanded(
              child: isQuerying
                  ? _buildSearchResults(context, people)
                  : catalogAsync.when(
                      loading: () => const SkeletonList(itemCount: 6),
                      error: (e, _) => ErrorView(error: e),
                      data: (catalog) => _buildCatalogView(context, catalog),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────── search results ──

  Widget _buildSearchResults(BuildContext context, List<UserProfile> people) {
    if (_searching) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SkeletonList(itemCount: 4, shrinkWrap: true),
      );
    }

    if (_skillResults.isEmpty && people.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        message:
            'Try searching for another skill (e.g. Flutter, Spanish) or username.',
      );
    }

    final initialKind = _activeKind == 'wanted' ? 'wanted' : 'offered';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (_skillResults.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              'SKILLS (${_skillResults.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 11,
                letterSpacing: 0.8,
                color: AppTheme.primaryColor,
              ),
            ),
          ),
          for (final skill in _skillResults)
            BentoCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 16,
              onTap: () => showSkillPeopleSheet(context, ref, skill,
                  initialKind: initialKind),
              child: Row(
                children: [
                  ThreeDIconPlate(
                    icon: categoryIcon(skill.category),
                    size: 38,
                    primaryColor: AppTheme.primaryColor,
                    secondaryColor: AppTheme.secondaryColor,
                    elevation: 3,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          skill.nameDisplay ?? skill.nameUpper,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          skill.category,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Explore',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(Icons.arrow_forward_rounded,
                            size: 13, color: AppTheme.primaryColor),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (people.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Text(
              'PEOPLE (${people.length})',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 11,
                letterSpacing: 0.8,
                color: AppTheme.secondaryColor,
              ),
            ),
          ),
          for (final p in people)
            BentoCard(
              margin: const EdgeInsets.only(bottom: 8),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 16,
              onTap: () => context.push('/users/${p.uid}'),
              child: Row(
                children: [
                  UserAvatar(profile: p, radius: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '@${p.username} · ★ ${p.averageRating?.toStringAsFixed(1) ?? '—'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SelfVouchBadge(uid: p.uid),
                      const SizedBox(width: 8),
                      AvailabilityBadge(status: p.availabilityStatus),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  // ──────────────────────────────────────────────────────── catalog explorer ──

  Widget _buildCatalogView(BuildContext context, List<Skill> catalog) {
    // Extract unique categories
    final categories = catalog.map((s) => s.category).toSet().toList()..sort();

    // Filter skills by selected category
    final filtered = _selectedCategory == null
        ? catalog
        : catalog.where((s) => s.category == _selectedCategory).toList();

    final initialKind = _activeKind == 'wanted' ? 'wanted' : 'offered';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Horizontal Category Filter Bar
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              _CategoryChip(
                label: 'All (${catalog.length})',
                icon: Icons.grid_view_rounded,
                isSelected: _selectedCategory == null,
                onTap: () => setState(() => _selectedCategory = null),
              ),
              for (final cat in categories)
                _CategoryChip(
                  label: cat,
                  icon: categoryIcon(cat),
                  isSelected: _selectedCategory == cat,
                  onTap: () => setState(() {
                    _selectedCategory = _selectedCategory == cat ? null : cat;
                  }),
                ),
            ],
          ),
        ),

        // Skill Demand Radar (Most wanted skills)
        const _DemandRadarCard(),

        // Skills List
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.school_outlined,
                  title: 'No skills found',
                  message: 'Try selecting another category or view All.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final skill = filtered[index];
                    return BentoCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      radius: 16,
                      onTap: () => showSkillPeopleSheet(
                        context,
                        ref,
                        skill,
                        initialKind: initialKind,
                      ),
                      child: Row(
                        children: [
                          ThreeDIconPlate(
                            icon: categoryIcon(skill.category),
                            size: 38,
                            primaryColor: AppTheme.primaryColor,
                            secondaryColor: AppTheme.secondaryColor,
                            elevation: 3,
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
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  skill.category,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.55),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color:
                                  AppTheme.primaryColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: AppTheme.primaryColor
                                    .withValues(alpha: 0.16),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _activeKind == 'wanted'
                                      ? Icons.lightbulb_rounded
                                      : Icons.school_rounded,
                                  size: 13,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _activeKind == 'wanted'
                                      ? 'Find Learners'
                                      : _activeKind == 'offered'
                                          ? 'Find Teachers'
                                          : 'Explore',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(Icons.chevron_right_rounded,
                                    size: 14, color: AppTheme.primaryColor),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ModePill extends StatelessWidget {
  const _ModePill({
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
          color: isSelected ? AppTheme.primaryColor : Colors.transparent,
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
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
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

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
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
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primaryColor
                : Theme.of(context).brightness == Brightness.dark
                    ? AppTheme.darkSurface
                    : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? AppTheme.primaryColor
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppTheme.primaryColor.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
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
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Representative icon per category
IconData categoryIcon(String category) {
  final c = category.toLowerCase();
  if (c.contains('coding') ||
      c.contains('programming') ||
      c.contains('development') ||
      c.contains('data')) {
    return Icons.code_rounded;
  }
  if (c.contains('music')) return Icons.music_note_rounded;
  if (c.contains('design') ||
      c.contains('art') ||
      c.contains('drawing') ||
      c.contains('fashion') ||
      c.contains('animation')) {
    return Icons.palette_rounded;
  }
  if (c.contains('language')) return Icons.translate_rounded;
  if (c.contains('business') ||
      c.contains('marketing') ||
      c.contains('finance') ||
      c.contains('economics') ||
      c.contains('career') ||
      c.contains('leadership')) {
    return Icons.business_center_rounded;
  }
  if (c.contains('fitness') ||
      c.contains('sports') ||
      c.contains('yoga') ||
      c.contains('dance')) {
    return Icons.fitness_center_rounded;
  }
  if (c.contains('cooking') || c.contains('baking')) {
    return Icons.restaurant_rounded;
  }
  if (c.contains('photo')) return Icons.photo_camera_rounded;
  return Icons.category_rounded;
}

final catalogProvider = StreamProvider.autoDispose<List<Skill>>((ref) {
  return ref.watch(skillsRepositoryProvider).watchCatalog();
});

final featuredSkillsProvider =
    FutureProvider.autoDispose<Set<String>>((ref) async {
  final db = ref.watch(firebaseBootstrapProvider).firestore;
  final doc =
      await db.collection('platformSettings').doc('featuredSkills').get();
  final ids = doc.data()?['ids'];
  if (ids is! List) return const <String>{};
  return {for (final v in ids) v.toString()};
});

final demandRadarProvider =
    FutureProvider.autoDispose<List<(String, int, bool)>>((ref) async {
  final wanted = await ref.watch(skillsRepositoryProvider).wantedSkillsSample();
  final featured = await ref.watch(featuredSkillsProvider.future);
  final counts = <String, int>{};
  for (final s in wanted) {
    counts[s.skillNameUpper] = (counts[s.skillNameUpper] ?? 0) + 1;
  }
  final ranked = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final items = [
    for (final e in ranked.take(14)) (e.key, e.value, featured.contains(e.key)),
  ];
  items.sort((a, b) {
    if (a.$3 != b.$3) return a.$3 ? -1 : 1;
    return b.$2.compareTo(a.$2);
  });
  return items.take(10).toList();
});

class _DemandRadarCard extends ConsumerWidget {
  const _DemandRadarCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final radar = ref.watch(demandRadarProvider);
    return radar.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: BentoCard(
            padding: const EdgeInsets.all(12),
            radius: 18,
            accentGlow: AppTheme.secondaryColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const ThreeDIconPlate(
                      icon: Icons.radar_rounded,
                      size: 24,
                      primaryColor: AppTheme.primaryColor,
                      secondaryColor: AppTheme.secondaryColor,
                      elevation: 2,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Trending Skill Demand',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text('Most wanted',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryColor)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (name, count, featured) in items)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                    ? AppTheme.darkSurface
                                    : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: featured
                                  ? AppTheme.warningColor.withValues(alpha: 0.5)
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                featured
                                    ? Icons.star_rounded
                                    : Icons.local_fire_department_rounded,
                                size: 14,
                                color: featured
                                    ? AppTheme.warningColor
                                    : count >= 5
                                        ? AppTheme.dangerColor
                                        : Theme.of(context)
                                            .colorScheme
                                            .secondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor
                                      .withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '$count',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
