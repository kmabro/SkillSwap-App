import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/matching_engine.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../discovery/screens/explore_screen.dart' show catalogProvider;
import '../../discovery/widgets/vouch_badge.dart';
import '../../../services/ai/ai_service.dart';
import '../../../services/repository_providers.dart';
import '../controllers/matches_controller.dart';
import '../widgets/match_explainer_sheet.dart';

class MatchesScreen extends ConsumerWidget {
  const MatchesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(matchFiltersProvider);
    final matches = ref.watch(matchesProvider(filters));
    final catalog = ref.watch(catalogProvider);
    final me = ref.watch(meProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Skill Matches')),
      body: MeshAtmosphere(
        child: Column(
          children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Available only'),
                  selected: filters.availableOnly,
                  onSelected: (v) => ref
                      .read(matchFiltersProvider.notifier)
                      .state = filters.copyWith(availableOnly: v),
                ),
                for (final level in SkillLevel.values)
                  FilterChip(
                    label: Text('Get: ${level.label}'),
                    selected: filters.level == level,
                    onSelected: (v) => ref
                        .read(matchFiltersProvider.notifier)
                        .state = filters.copyWith(
                            level: level, clearLevel: !v),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: filters.skillQuery,
                    decoration: const InputDecoration(
                      labelText: 'Filter by skill name',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onFieldSubmitted: (v) => ref
                        .read(matchFiltersProvider.notifier)
                        .state = filters.copyWith(skillQuery: v),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(AppRadii.field),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<SortOption>(
                      value: filters.sort,
                      borderRadius: BorderRadius.circular(12),
                      icon: const Icon(Icons.sort_rounded, size: 18),
                      items: const [
                        DropdownMenuItem(
                            value: SortOption.best, child: Text('Best')),
                        DropdownMenuItem(
                            value: SortOption.latest, child: Text('Latest')),
                        DropdownMenuItem(
                            value: SortOption.rating, child: Text('Rating')),
                        DropdownMenuItem(
                            value: SortOption.availability,
                            child: Text('Availability')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          ref.read(matchFiltersProvider.notifier).state =
                              filters.copyWith(sort: v);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Category filter (web parity): options come from the live catalog.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: catalog.when(
              data: (skills) {
                final categories = skills
                    .map((s) => s.category)
                    .where((c) => c.trim().isNotEmpty)
                    .toSet()
                    .toList()
                  ..sort();
                if (categories.isEmpty) return const SizedBox.shrink();
                return DropdownButtonFormField<String>(
                  initialValue: filters.category,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    prefixIcon: Icon(Icons.category_outlined),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Any category')),
                    for (final c in categories)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: (v) => ref
                      .read(matchFiltersProvider.notifier)
                      .state = filters.copyWith(category: v ?? ''),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (e, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: matches.when(
              loading: () => const SkeletonCardList(itemCount: 4),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () =>
                    ref.invalidate(matchesProvider(filters)),
              ),
              data: (results) {
                if (results.isEmpty) {
                  final hasEnoughSkills =
                      me != null && me.offeredCount > 0 && me.wantedCount > 0;
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: BentoCard(
                        accentGlow: AppTheme.primaryColor,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                        radius: 24,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ThreeDIconPlate(
                              icon: hasEnoughSkills
                                  ? Icons.hub_rounded
                                  : Icons.school_rounded,
                              size: 56,
                              primaryColor: AppTheme.primaryColor,
                              secondaryColor: AppTheme.secondaryColor,
                              elevation: 4,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              hasEnoughSkills
                                  ? 'No Skill Matches Yet'
                                  : 'Welcome to SkillSwap!',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              hasEnoughSkills
                                  ? 'SkillSwap pairs learners when what you offer matches what someone wants, and vice versa. Add more skills to unlock exchanges!'
                                  : 'Add at least 1 skill you can teach and 1 skill you want to learn to see your matches.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.70),
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 22),
                            FilledButton.icon(
                              onPressed: () => context.push('/profile/skills'),
                              icon: const Icon(Icons.add_task_rounded, size: 18),
                              label: Text(hasEnoughSkills
                                  ? 'Add More Skills'
                                  : '+ Add My Skills'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async =>
                      ref.refresh(matchesProvider(filters)),
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: results.length,
                    itemBuilder: (context, i) => FadeIn(
                      delay: Duration(milliseconds: 40 * (i % 6)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: _MatchCard(result: results[i]),
                      ),
                    ),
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

class _MatchCard extends ConsumerStatefulWidget {
  const _MatchCard({required this.result});

  final MatchResult result;

  @override
  ConsumerState<_MatchCard> createState() => _MatchCardState();
}

class _MatchCardState extends ConsumerState<_MatchCard> {
  bool _sending = false;
  String? _teachId;
  String? _receiveId;

  /// The pair currently in effect: the user's explicit selection, or the
  /// engine's best pair by default.
  SkillPairOption get _effectivePair {
    final pairs = widget.result.pairs;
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

  /// Web parity: strength recomputed for the selected pair
  /// (= clamp(70 + pair points, 0, 100)).
  int get _liveStrength =>
      (70 + _effectivePair.points).clamp(0, 100).toInt();

  Future<void> _showIcebreaker(
      BuildContext context, UserProfile profile) async {
    final me = ref.read(meProvider).value;
    final pair = _effectivePair;
    unawaited(showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return FutureBuilder<String>(
          future: ref.read(aiServiceProvider).icebreaker(
                myName: me?.name ?? 'Me',
                theirName: profile.name,
                iTeach: pair.teachSkill.displayLabel,
                iLearn: pair.receiveSkill.displayLabel,
              ),
          builder: (context, snap) {
            final message = snap.data;
            return AlertDialog(
              title: const Row(children: [
                Icon(Icons.waving_hand, size: 20),
                SizedBox(width: 8),
                Text('Suggested opener'),
              ]),
              content: snap.hasError
                  ? Text('${snap.error}')
                  : message == null
                      ? const SizedBox(
                          height: 48,
                          child: Center(
                              child: CircularProgressIndicator(strokeWidth: 2)))
                      : Text(message, style: const TextStyle(fontSize: 15)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
                if (message != null)
                  FilledButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: message));
                      Navigator.pop(dialogContext);
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Copied — paste it in chat!')));
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copy'),
                  ),
              ],
            );
          },
        );
      },
    ));
  }

  Future<void> _sendRequest() async {
    if (_sending) return;
    unawaited(HapticFeedback.lightImpact());
    final pair = _effectivePair;
    setState(() => _sending = true);
    final error = await sendExchangeRequest(
      ref,
      widget.result.candidate.profile.uid,
      teachSkillId: pair.teachSkill.skillId,
      teachSkillName: pair.teachSkill.skillNameUpper,
      receiveSkillId: pair.receiveSkill.skillId,
      receiveSkillName: pair.receiveSkill.skillNameUpper,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(error ?? 'Request sent!'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // A result with no complementary pair can reach here after skills change;
    // _effectivePair used to call pairs.first and crash the whole screen.
    if (widget.result.pairs.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('This match no longer has a shared skill pair.'),
        ),
      );
    }
    final theme = Theme.of(context);
    final profile = widget.result.candidate.profile;
    final successTint = AppTints.success(theme.brightness);
    final infoTint = AppTints.info(theme.brightness);
    final warningTint = AppTints.warning(theme.brightness);

    final glow = _liveStrength >= 80
        ? AppTheme.secondaryColor
        : AppTheme.primaryColor;

    return BentoCard(
      padding: const EdgeInsets.all(16),
      radius: 20,
      accentGlow: glow,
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
                    Text(profile.name, style: theme.textTheme.titleMedium),
                    // Line 1: @username · Location
                    Row(
                      children: [
                        Text(
                          '@${profile.username}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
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
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              profile.location.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontSize: 11.5),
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
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (profile.receivedRequestCount >= 3)
                      Text(
                        'Replies to '
                        '${((profile.acceptedRequestCount / profile.receivedRequestCount) * 100).clamp(0, 100).round()}%'
                        ' of requests',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontSize: 10.5),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AvailabilityBadge(status: profile.availabilityStatus),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.star_rounded,
                          size: 14, color: warningTint.color),
                      const SizedBox(width: 2),
                      Text(
                        profile.averageRating?.toStringAsFixed(1) ?? '—',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: warningTint.onContainer,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(width: 10),
              // Score ring doubles as the "why this match?" affordance.
              Tooltip(
                message: 'Why this match?',
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => MatchExplainerSheet.show(
                    context,
                    result: widget.result,
                    pair: _effectivePair,
                    strength: _liveStrength,
                  ),
                  child: _ScoreRing(percent: _liveStrength, size: 48),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SkillColumn(
                  label: 'You learn',
                  labelColor: infoTint.onContainer,
                  labelIcon: Icons.south_west_rounded,
                  skills: widget.result.receiveOptions,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SkillColumn(
                  label: 'You teach',
                  labelColor: successTint.onContainer,
                  labelIcon: Icons.north_east_rounded,
                  skills: widget.result.teachOptions,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Direct Swap Pair Selector (DBMS parity): handles multi-skill overlap
          Builder(builder: (context) {
            final teachOptions = <UserSkill>[];
            for (final p in widget.result.pairs) {
              if (!teachOptions.any((s) => s.skillId == p.teachSkill.skillId)) {
                teachOptions.add(p.teachSkill);
              }
            }
            final currentTeach = _effectivePair.teachSkill;
            final receiveOptions = widget.result.pairs
                .where((p) => p.teachSkill.skillId == currentTeach.skillId)
                .map((p) => p.receiveSkill)
                .toList();

            if (widget.result.pairs.length > 1) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: AppTheme.primaryColor.withValues(alpha: 0.15)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.swap_horiz_rounded,
                            size: 16, color: AppTheme.primaryColor),
                        const SizedBox(width: 6),
                        Text(
                          'Exchange Combination (${widget.result.pairs.length} options)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: currentTeach.skillId,
                            isExpanded: true,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: 'You Teach',
                              labelStyle: const TextStyle(fontSize: 12),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              filled: true,
                              fillColor: theme.colorScheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                    color: theme.colorScheme.outlineVariant),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                    color: theme.colorScheme.outlineVariant),
                              ),
                            ),
                            items: [
                              for (final s in teachOptions)
                                DropdownMenuItem(
                                  value: s.skillId,
                                  child: Text(
                                    s.displayLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(() {
                              _teachId = v;
                              final next = widget.result.pairs
                                  .firstWhere((p) => p.teachSkill.skillId == v);
                              _receiveId = next.receiveSkill.skillId;
                            }),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.arrow_forward_rounded,
                              size: 16, color: Colors.grey),
                        ),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _effectivePair.receiveSkill.skillId,
                            isExpanded: true,
                            isDense: true,
                            decoration: InputDecoration(
                              labelText: 'You Learn',
                              labelStyle: const TextStyle(fontSize: 12),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              filled: true,
                              fillColor: theme.colorScheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                    color: theme.colorScheme.outlineVariant),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide(
                                    color: theme.colorScheme.outlineVariant),
                              ),
                            ),
                            items: [
                              for (final s in receiveOptions)
                                DropdownMenuItem(
                                  value: s.skillId,
                                  child: Text(
                                    s.displayLabel,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _receiveId = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }

            // Single pair
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.12)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'You teach: ${_effectivePair.teachSkill.displayLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.swap_horiz_rounded,
                        size: 16, color: Colors.grey),
                  ),
                  Expanded(
                    child: Text(
                      'You learn: ${_effectivePair.receiveSkill.displayLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.secondaryColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            );
          }),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_liveStrength% match',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: theme.colorScheme.primary),
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: _liveStrength / 100),
                        duration: const Duration(milliseconds: 400),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 5,
                          backgroundColor:
                              theme.colorScheme.primary.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: () => context.push('/users/${profile.uid}'),
                child: const Text('Profile'),
              ),
              IconButton(
                tooltip: 'AI icebreaker',
                icon: const Icon(Icons.waving_hand, size: 20),
                onPressed: _sending
                    ? null
                    : () => _showIcebreaker(context, profile),
              ),
              const SizedBox(width: 4),
              if (widget.result.candidate.hasAcceptedRequestWithMe)
                OutlinedButton(
                  onPressed: () => context.push('/chat/${profile.uid}'),
                  child: const Text('Chat'),
                )
              else
                FilledButton(
                  onPressed: _sending ? null : _sendRequest,
                  child: _sending
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Exchange'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Teach / learn option column with a tinted direction label.
class _SkillColumn extends StatelessWidget {
  const _SkillColumn({
    required this.label,
    required this.labelColor,
    required this.labelIcon,
    required this.skills,
  });

  final String label;
  final Color labelColor;
  final IconData labelIcon;
  final List<UserSkill> skills;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: labelColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: labelColor.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(labelIcon, size: 12, color: labelColor),
              const SizedBox(width: 4),
              Text(
                label.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: labelColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (skills.isEmpty)
            Text('—', style: theme.textTheme.bodySmall)
          else
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final s in skills)
                  SkillChip(
                    label: s.displayLabel,
                    level: s.level,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Circular match-strength ring with a brand sweep-gradient arc.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.percent, this.size = 48});

  final int percent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: percent / 100),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => CustomPaint(
        size: Size.square(size),
        painter: _RingPainter(
          progress: value,
          trackColor: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        ),
        child: SizedBox(
          width: size,
          height: size,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$percent%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.primaryColor,
                  letterSpacing: -0.3,
                ),
              ),
              const Text(
                'MATCH',
                style: TextStyle(
                  fontSize: 6.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: AppTheme.secondaryColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress, required this.trackColor});

  final double progress;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 4.5;
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawArc(inset, 0, math.pi * 2, false, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [AppTheme.primaryColor, AppTheme.secondaryColor],
      ).createShader(inset);
    canvas.drawArc(inset, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
