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
import '../../../domain/logic/matching_engine.dart';
import '../../../domain/logic/user_ranking.dart';
import '../../../domain/logic/validators.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/firebase/firebase_providers.dart';
import '../../../services/repository_providers.dart';
import '../../matching/controllers/matches_controller.dart';
import '../../requests/widgets/swap_proposal_sheet.dart';
import '../widgets/skill_people_sheet.dart';
import '../widgets/vouch_badge.dart';

/// Explore: Discover mutual matches, catalog skills, and ranked community members
/// with real-time online presence, comprehensive filters, and smart reciprocal matching.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key, this.initialTab, this.initialCategory});

  final int? initialTab;
  final String? initialCategory;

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
  late int _selectedTab; // 0 = Matches for You, 1 = Skills, 2 = Community

  // Community filters & sorting
  CommunitySortOption _selectedSort = CommunitySortOption.recommended;
  bool _onlineOnly = false;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab ?? 0;
    _selectedCategory = widget.initialCategory;
  }

  @override
  void didUpdateWidget(covariant ExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != null &&
        widget.initialCategory != _selectedCategory) {
      setState(() => _selectedCategory = widget.initialCategory);
    }
    if (widget.initialTab != null && widget.initialTab != _selectedTab) {
      setState(() => _selectedTab = widget.initialTab!);
    }
  }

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
        title: const Text('Explore Skills & Peers'),
      ),
      body: MeshAtmosphere(
        child: Column(
          children: [
            // Segmented 3-way mode switcher: Matches for You, Skills, Community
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
                        label: 'For You',
                        icon: Icons.auto_awesome_rounded,
                        isSelected: _selectedTab == 0,
                        onTap: () => setState(() => _selectedTab = 0),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _TabPill(
                        label: 'Skills',
                        icon: Icons.school_rounded,
                        isSelected: _selectedTab == 1,
                        onTap: () => setState(() => _selectedTab = 1),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: _TabPill(
                        label: 'Community',
                        icon: Icons.people_alt_rounded,
                        isSelected: _selectedTab == 2,
                        onTap: () => setState(() => _selectedTab = 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Sticky Search Header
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
                    filled: false,
                    fillColor: Colors.transparent,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4, vertical: 12),
                    hintText: _selectedTab == 0
                        ? 'Search matches by skill or peer name...'
                        : _selectedTab == 1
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

            // Main Body: Search Results OR Active Tab View
            Expanded(
              child: isQuerying
                  ? _buildSearchResults(context, people)
                  : switch (_selectedTab) {
                      0 => _buildMatchesView(context),
                      1 => catalogAsync.when(
                          loading: () => const SkeletonList(itemCount: 6),
                          error: (e, _) => ErrorView(error: e),
                          data: (catalog) => _buildCatalogView(context, catalog),
                        ),
                      _ => _buildCommunityView(context),
                    },
            ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────── TAB 0: MATCHES FOR YOU ──

  Widget _buildMatchesView(BuildContext context) {
    final filters = ref.watch(matchFiltersProvider);
    final matchesAsync = ref.watch(matchesProvider(filters));
    final me = ref.watch(meProvider).value;

    final hasSkills = me != null && (me.offeredCount > 0 || me.wantedCount > 0);
    if (!hasSkills) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: BentoCard(
            accentGlow: AppTheme.primaryColor,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            radius: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ThreeDIconPlate(
                  icon: Icons.auto_awesome_rounded,
                  size: 50,
                  primaryColor: AppTheme.primaryColor,
                  secondaryColor: AppTheme.secondaryColor,
                  elevation: 4,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Unlock Mutual Matches',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Add what you can teach and what you want to learn. Our engine will pair you with peers for equal exchanges.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => context.push('/profile/skills'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Skills to Profile',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return matchesAsync.when(
      loading: () => const SkeletonList(itemCount: 4),
      error: (e, _) => ErrorView(
        error: e,
        onRetry: () => ref.invalidate(matchesProvider(filters)),
      ),
      data: (results) {
        if (results.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: BentoCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
                radius: 18,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.handshake_outlined,
                        size: 44, color: AppTheme.primaryColor),
                    const SizedBox(height: 12),
                    const Text(
                      'No Direct Matches Right Now',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'SkillSwap connects you when you want to learn what someone teaches, and you can teach what they want to learn. Add more skills to find your swap partner!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton(
                          onPressed: () => context.push('/profile/skills'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Add More Skills'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => setState(() => _selectedTab = 2),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('Browse Community'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(matchesProvider(filters)),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: results.length,
            itemBuilder: (context, index) {
              return _ExploreMatchCard(result: results[index]);
            },
          ),
        );
      },
    );
  }

  // ──────────────────────────────────────────────────────── TAB 1: CATALOG SKILLS ──

  Widget _buildCatalogView(BuildContext context, List<Skill> catalog) {
    final categories = catalog
        .map((s) => s.category)
        .where((c) => c.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final filtered = _selectedCategory == null
        ? catalog
        : catalog.where((s) => s.category == _selectedCategory).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Horizontal Category Filter Bar
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final skill = filtered[index];
                    final displayName = Validators.formatSkillDisplayName(
                        skill.nameDisplay ?? skill.nameUpper);
                    return BentoCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 11),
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
                            size: 36,
                            primaryColor: AppTheme.primaryColor,
                            secondaryColor: AppTheme.secondaryColor,
                            elevation: 2,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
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

  // ──────────────────────────────────────────────────────── TAB 2: COMMUNITY ──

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
        final seenUids = <String>{};
        final seenUsernames = <String>{};
        var list = users
            .where((u) =>
                u.uid != myUid &&
                u.uid.isNotEmpty &&
                seenUids.add(u.uid) &&
                (u.username.isEmpty ||
                    seenUsernames.add(u.username.toLowerCase())))
            .toList();

        // Apply filters
        if (_onlineOnly) {
          list = list.where((u) => u.isOnline).toList();
        }

        // Apply dynamic composite sorting
        list = UserRanking.sort(list, _selectedSort);

        return Column(
          children: [
            // Filter and Sort Chips Bar
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  // Sort Selector
                  _SortButton(
                    currentSort: _selectedSort,
                    onSelected: (sort) => setState(() => _selectedSort = sort),
                  ),
                  const SizedBox(width: 8),

                  // Filter: Online Now
                  FilterChip(
                    avatar: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                    ),
                    label: const Text('Online now',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                    selected: _onlineOnly,
                    onSelected: (v) => setState(() => _onlineOnly = v),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),

            // Members List
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.person_search_outlined,
                                size: 48, color: Colors.grey),
                            const SizedBox(height: 10),
                            const Text(
                              'No members match filters',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Try clearing filters to view all community members.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () {
                                setState(() {
                                  _onlineOnly = false;
                                  _selectedSort =
                                      CommunitySortOption.recommended;
                                });
                              },
                              child: const Text('Reset Filters'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: () async => ref.invalidate(topUsersProvider),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: list.length,
                        itemBuilder: (context, index) {
                          return _ExploreUserCard(profile: list[index]);
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  // ──────────────────────────────────────────────────────── UNIFIED SEARCH ──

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
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              radius: 16,
              onTap: () => showSkillPeopleSheet(context, ref, skill),
              child: Row(
                children: [
                  ThreeDIconPlate(
                    icon: categoryIcon(skill.category),
                    size: 36,
                    primaryColor: AppTheme.primaryColor,
                    secondaryColor: AppTheme.secondaryColor,
                    elevation: 2,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          Validators.formatSkillDisplayName(
                              skill.nameDisplay ?? skill.nameUpper),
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
}

// ──────────────────────────────────────────────────────── MATCH CARD (TAB 0) ──

class _ExploreMatchCard extends ConsumerStatefulWidget {
  const _ExploreMatchCard({required this.result});

  final MatchResult result;

  @override
  ConsumerState<_ExploreMatchCard> createState() => _ExploreMatchCardState();
}

class _ExploreMatchCardState extends ConsumerState<_ExploreMatchCard> {
  String? _teachId;
  String? _receiveId;

  SkillPairOption get _effectivePair {
    final pairs = widget.result.pairs;
    if (pairs.isEmpty) {
      return SkillPairOption(
        teachSkill: widget.result.teachOptions.first,
        receiveSkill: widget.result.receiveOptions.first,
        points: 0,
      );
    }
    if (_teachId != null && _receiveId != null) {
      for (final p in pairs) {
        if (p.teachSkill.skillId == _teachId &&
            p.receiveSkill.skillId == _receiveId) {
          return p;
        }
      }
    }
    return pairs.first;
  }

  int get _liveStrength {
    final myProfile = ref.watch(meProvider).value;
    return MatchingEngine.computeMatchStrength(
      candidate: widget.result.candidate.profile,
      myProfile: myProfile,
      pair: _effectivePair,
      totalPairs: widget.result.pairs.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = widget.result.candidate.profile;
    final pair = _effectivePair;

    final teachText = pair.teachSkill.displayLabel;
    final receiveText = pair.receiveSkill.displayLabel;

    // Distinct skills for swap selection (active only if multiple distinct skills exist)
    final distinctTeach = <UserSkill>[];
    for (final pr in widget.result.pairs) {
      if (!distinctTeach.any((s) => s.skillId == pr.teachSkill.skillId)) {
        distinctTeach.add(pr.teachSkill);
      }
    }
    final currentTeach = _effectivePair.teachSkill;
    final matchingReceive = <UserSkill>[];
    for (final pr in widget.result.pairs) {
      if (pr.teachSkill.skillId == currentTeach.skillId &&
          !matchingReceive.any((s) => s.skillId == pr.receiveSkill.skillId)) {
        matchingReceive.add(pr.receiveSkill);
      }
    }

    return BentoCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Avatar with green dot, Name, rating, match score
          Row(
            children: [
              GestureDetector(
                onTap: () => context.push('/users/${p.uid}'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: UserAvatar(profile: p, radius: 21, showOnlineDot: true),
                ),
              ),
              const SizedBox(width: 10),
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
                    // Line 1: @username · Location
                    Row(
                      children: [
                        Text(
                          '@${p.username}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.60),
                          ),
                        ),
                        const SizedBox(width: 4),
                        SelfVouchBadge(uid: p.uid),
                        if (p.location.trim().isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text('·',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.4))),
                          ),
                          Icon(Icons.location_on_outlined,
                              size: 11.5,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55)),
                          const SizedBox(width: 1),
                          Flexible(
                            child: Text(
                              p.location.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    // Line 2: Languages
                    if (p.languages.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.translate_rounded,
                              size: 11.5,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              p.languages.keys.join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF7515D5), Color(0xFF9333EA)],
                      ),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7515D5).withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.bolt_rounded,
                            size: 12.5, color: Colors.amber),
                        const SizedBox(width: 2),
                        Text(
                          '$_liveStrength% Match',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 10.5,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.warningColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded,
                            size: 12, color: AppTheme.warningColor),
                        const SizedBox(width: 2),
                        Text(
                          p.averageRating != null
                              ? p.averageRating!.toStringAsFixed(1)
                              : '—',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.warningColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Reciprocal Exchange summary box (clean, modern skill pods with centered swap badge)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.03)
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Headers Row
                const Row(
                  children: [
                    Text(
                      'YOU TEACH',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                        letterSpacing: 0.5,
                      ),
                    ),
                    Spacer(),
                    Text(
                      'THEY TEACH',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.secondaryColor,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                // Skills & Centered Swap Icon Row
                Row(
                  children: [
                    // Left Skill Pod: You Teach
                    Expanded(
                      child: distinctTeach.length > 1
                          ? Container(
                              height: 36,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: AppTheme.primaryColor
                                        .withValues(alpha: 0.25)),
                              ),
                              child: Theme(
                                data: theme.copyWith(canvasColor: theme.cardColor),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: currentTeach.skillId,
                                    isExpanded: true,
                                    isDense: true,
                                    icon: const Icon(Icons.arrow_drop_down_rounded,
                                        size: 18, color: AppTheme.primaryColor),
                                    items: [
                                      for (final s in distinctTeach)
                                        DropdownMenuItem(
                                          value: s.skillId,
                                          child: Text(
                                            s.displayLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        _teachId = v;
                                        final next = widget.result.pairs.firstWhere(
                                          (p) => p.teachSkill.skillId == v,
                                          orElse: () => widget.result.pairs.first,
                                        );
                                        _receiveId = next.receiveSkill.skillId;
                                      });
                                    },
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              height: 36,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: AppTheme.primaryColor
                                        .withValues(alpha: 0.20)),
                              ),
                              child: Text(
                                teachText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                    ),

                    // Center floating swap badge (centered between the two skill pods)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant
                                .withValues(alpha: 0.6),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(Icons.swap_horiz_rounded,
                              size: 16, color: AppTheme.primaryColor),
                        ),
                      ),
                    ),

                    // Right Skill Pod: They Teach
                    Expanded(
                      child: matchingReceive.length > 1
                          ? Container(
                              height: 36,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: BoxDecoration(
                                color: AppTheme.secondaryColor
                                    .withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: AppTheme.secondaryColor
                                        .withValues(alpha: 0.25)),
                              ),
                              child: Theme(
                                data: theme.copyWith(canvasColor: theme.cardColor),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: _effectivePair.receiveSkill.skillId,
                                    isExpanded: true,
                                    isDense: true,
                                    alignment: AlignmentDirectional.centerEnd,
                                    icon: const Icon(Icons.arrow_drop_down_rounded,
                                        size: 18, color: AppTheme.secondaryColor),
                                    items: [
                                      for (final s in matchingReceive)
                                        DropdownMenuItem(
                                          value: s.skillId,
                                          child: Text(
                                            s.displayLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.end,
                                            style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v == null) return;
                                      setState(() {
                                        _receiveId = v;
                                      });
                                    },
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              height: 36,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.symmetric(horizontal: 9),
                              decoration: BoxDecoration(
                                color: AppTheme.secondaryColor
                                    .withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: AppTheme.secondaryColor
                                        .withValues(alpha: 0.20)),
                              ),
                              child: Text(
                                receiveText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Compact Action Buttons with fixed height
          SizedBox(
            height: 38,
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 0),
                      backgroundColor: AppTheme.primaryColor,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: () => showSwapProposalSheet(
                      context,
                      ref,
                      p,
                      preselectedTheirSkillId: pair.receiveSkill.skillId,
                      preselectedMySkillId: pair.teachSkill.skillId,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                    label: const Text(
                      'Propose Swap',
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 0),
                    side: BorderSide(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.8),
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => context.push('/chat/${p.uid}'),
                  icon:
                      const Icon(Icons.chat_bubble_outline_rounded, size: 14),
                  label: const Text(
                    'Chat',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────── COMPACT PEER CARD ──

class _ExploreUserCard extends ConsumerWidget {
  const _ExploreUserCard({required this.profile});

  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final skillsAsync = ref.watch(userSkillsForProvider(profile.uid));
    final skills = skillsAsync.value ?? const [];
    final teaches =
        skills.where((s) => s.kind == SkillKind.offered).toList();
    final wants =
        skills.where((s) => s.kind == SkillKind.wanted).toList();

    return BentoCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Avatar with strict real-time green online dot
              GestureDetector(
                onTap: () => context.push('/users/${profile.uid}'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: UserAvatar(profile: profile, radius: 21, showOnlineDot: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    // Line 1: @username · Location
                    Row(
                      children: [
                        Text(
                          '@${profile.username}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.60),
                          ),
                        ),
                        const SizedBox(width: 4),
                        SelfVouchBadge(uid: profile.uid),
                        if (profile.location.trim().isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text('·',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.4))),
                          ),
                          Icon(Icons.location_on_outlined,
                              size: 11.5,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55)),
                          const SizedBox(width: 1),
                          Flexible(
                            child: Text(
                              profile.location.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    // Line 2: Languages
                    if (profile.languages.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.translate_rounded,
                              size: 11.5,
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55)),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              profile.languages.keys.join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AvailabilityBadge(status: profile.availabilityStatus),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded,
                          size: 13, color: AppTheme.warningColor),
                      const SizedBox(width: 2),
                      Text(
                        profile.averageRating != null
                            ? profile.averageRating!.toStringAsFixed(1)
                            : '—',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: profile.averageRating != null
                                ? null
                                : AppTheme.warningColor),
                      ),
                      if (profile.completedExchanges > 0) ...[
                        Text(
                          ' · ${profile.completedExchanges} swaps',
                          style: TextStyle(
                            fontSize: 10,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),


          // Skills preview: Offers & Wants
          if (teaches.isNotEmpty || wants.isNotEmpty) ...[
            const SizedBox(height: 7),
            if (teaches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Offers: ',
                      style: TextStyle(
                        fontSize: 10.5,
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
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                t.displayLabel,
                                style: const TextStyle(
                                  fontSize: 10,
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
                      fontSize: 10.5,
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
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.secondaryColor
                                  .withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              w.displayLabel,
                              style: const TextStyle(
                                fontSize: 10,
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

          const SizedBox(height: 8),

          // Community Card Actions: View Profile (Primary) + Chat (Compact)
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 5),
                    backgroundColor: AppTheme.primaryColor,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => context.push('/users/${profile.uid}'),
                  icon: const Icon(Icons.person_outline_rounded, size: 14),
                  label: const Text(
                    'View Profile',
                    style:
                        TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () => context.push('/chat/${profile.uid}'),
                icon:
                    const Icon(Icons.chat_bubble_outline_rounded, size: 13),
                label: const Text(
                  'Chat',
                  style:
                      TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ──────────────────────────────────────────────────────── SORT BUTTON & SHEET ──

class _SortButton extends StatelessWidget {
  const _SortButton({
    required this.currentSort,
    required this.onSelected,
  });

  final CommunitySortOption currentSort;
  final ValueChanged<CommunitySortOption> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<CommunitySortOption>(
      initialValue: currentSort,
      onSelected: onSelected,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.primaryColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort_rounded,
                size: 14, color: AppTheme.primaryColor),
            const SizedBox(width: 4),
            Text(
              currentSort.label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryColor,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.arrow_drop_down_rounded,
                size: 16, color: AppTheme.primaryColor),
          ],
        ),
      ),
      itemBuilder: (context) => [
        for (final opt in CommunitySortOption.values)
          PopupMenuItem(
            value: opt,
            child: Row(
              children: [
                if (opt == currentSort)
                  const Icon(Icons.check_rounded,
                      size: 16, color: AppTheme.primaryColor)
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 8),
                Text(opt.label,
                    style: TextStyle(
                      fontWeight: opt == currentSort
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: opt == currentSort ? AppTheme.primaryColor : null,
                    )),
              ],
            ),
          ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────── TAB PILL & CHIPS ──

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
              size: 15,
              color: isSelected ? AppTheme.primaryColor : Colors.grey,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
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
      c.contains('software') ||
      c.contains('development') ||
      c.contains('data') ||
      c.contains('api') ||
      c.contains('backend') ||
      c.contains('frontend')) {
    return Icons.code_rounded;
  }
  if (c.contains('ai') || c.contains('machine learning') || c.contains('intelligence')) {
    return Icons.psychology_rounded;
  }
  if (c.contains('music') || c.contains('audio') || c.contains('singing') || c.contains('guitar')) {
    return Icons.music_note_rounded;
  }
  if (c.contains('design') ||
      c.contains('art') ||
      c.contains('ui') ||
      c.contains('ux') ||
      c.contains('drawing') ||
      c.contains('animation') ||
      c.contains('graphic')) {
    return Icons.palette_rounded;
  }
  if (c.contains('language') || c.contains('english') || c.contains('spanish')) {
    return Icons.translate_rounded;
  }
  if (c.contains('business') ||
      c.contains('marketing') ||
      c.contains('finance') ||
      c.contains('economics') ||
      c.contains('career') ||
      c.contains('leadership') ||
      c.contains('management')) {
    return Icons.business_center_rounded;
  }
  if (c.contains('fitness') ||
      c.contains('sports') ||
      c.contains('yoga') ||
      c.contains('workout')) {
    return Icons.fitness_center_rounded;
  }
  if (c.contains('cooking') || c.contains('baking') || c.contains('culinary')) {
    return Icons.restaurant_rounded;
  }
  if (c.contains('photo') || c.contains('video')) {
    return Icons.photo_camera_rounded;
  }
  return Icons.category_rounded;
}

final catalogProvider = StreamProvider.autoDispose<List<Skill>>((ref) {
  return ref.watch(skillsRepositoryProvider).watchCatalog();
});
