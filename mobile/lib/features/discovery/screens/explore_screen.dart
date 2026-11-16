import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';
import '../../requests/widgets/swap_proposal_sheet.dart';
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

  String? _selectedCategory;
  int _selectedTab = 0; // 0 = Skills, 1 = Community Members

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
            // Segmented mode switcher: Skills vs Community Members
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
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
                      child: _TabPill(
                        label: 'Skills',
                        icon: Icons.school_rounded,
                        isSelected: _selectedTab == 0,
                        onTap: () => setState(() => _selectedTab = 0),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _TabPill(
                        label: 'Community Members',
                        icon: Icons.people_alt_rounded,
                        isSelected: _selectedTab == 1,
                        onTap: () => setState(() => _selectedTab = 1),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Sticky Search & Filter Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: BentoCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                radius: 18,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => _onSearchChanged(),
                  decoration: InputDecoration(
                    hintText: _selectedTab == 0
                        ? 'Search skills (e.g. Flutter, Spanish, UI/UX)...'
                        : 'Search members by name or @username...',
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

            // Main Body: Search Results OR Tab View
            Expanded(
              child: isQuerying
                  ? _buildSearchResults(context, people)
                  : (_selectedTab == 0
                      ? catalogAsync.when(
                          loading: () => const SkeletonList(itemCount: 6),
                          error: (e, _) => ErrorView(error: e),
                          data: (catalog) => _buildCatalogView(context, catalog),
                        )
                      : _buildCommunityView(context)),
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
              onTap: () => showSkillPeopleSheet(context, ref, skill),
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
                        SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded,
                            size: 14, color: AppTheme.primaryColor),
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
            _ExploreUserCard(profile: p),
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
                                      fontSize: 14),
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
                                SizedBox(width: 2),
                                Icon(Icons.chevron_right_rounded,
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

  Widget _buildCommunityView(BuildContext context) {
    final topUsersAsync = ref.watch(topUsersProvider);
    final myUid = ref.watch(currentUidProvider);

    return topUsersAsync.when(
      loading: () => const SkeletonList(itemCount: 5),
      error: (e, _) => ErrorView(
        error: e,
        onRetry: () => ref.invalidate(topUsersProvider),
      ),
      data: (users) {
        final list = users.where((u) => u.uid != myUid).toList();
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'No community members yet',
            message: 'Check back soon as more learners join SkillSwap!',
          );
        }
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(topUsersProvider),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: list.length,
            itemBuilder: (context, index) {
              return _ExploreUserCard(profile: list[index]);
            },
          ),
        );
      },
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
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
      behavior: HitTestBehavior.opaque,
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
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppTheme.primaryColor : Colors.grey,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? Theme.of(context).colorScheme.onSurface
                    : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExploreUserCard extends ConsumerWidget {
  const _ExploreUserCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final skillsAsync = ref.watch(userSkillsForProvider(profile.uid));
    final skills = skillsAsync.value ?? const [];
    final teaches =
        skills.where((s) => s.kind == SkillKind.offered).take(3).toList();
    final wants =
        skills.where((s) => s.kind == SkillKind.wanted).take(3).toList();

    return BentoCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      radius: 18,
      onTap: () => context.push('/users/${profile.uid}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(profile: profile, radius: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14.5),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '@${profile.username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        SelfVouchBadge(uid: profile.uid),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AvailabilityBadge(status: profile.availabilityStatus),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded,
                          size: 14, color: Colors.amber),
                      const SizedBox(width: 2),
                      Text(
                        profile.averageRating != null
                            ? profile.averageRating!.toStringAsFixed(1)
                            : 'New',
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          if (teaches.isNotEmpty || wants.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (teaches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Teaches: ',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    Expanded(
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final t in teaches)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                t.skillNameUpper,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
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
            if (wants.isNotEmpty)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Wants: ',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.secondaryColor,
                    ),
                  ),
                  Expanded(
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final w in wants)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.secondaryColor
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              w.skillNameUpper,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.secondaryColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    backgroundColor: AppTheme.primaryColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => showSwapProposalSheet(context, ref, profile),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                  label: const Text(
                    'Propose Swap',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => context.push('/chat/${profile.uid}'),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 14),
                label: const Text(
                  'Chat',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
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
