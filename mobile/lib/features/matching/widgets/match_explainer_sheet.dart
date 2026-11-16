import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/matching_engine.dart';
import '../../../domain/models/skill.dart';
import '../../../services/repository_providers.dart';

/// "Why we matched you" — renders the engine's level-compatibility points in
/// plain language, so matching reads as a transparent algorithm instead of a
/// black box. Opened by tapping the match % on a match card.
class MatchExplainerSheet extends ConsumerWidget {
  const MatchExplainerSheet({
    super.key,
    required this.result,
    required this.pair,
    required this.strength,
  });

  final MatchResult result;
  final SkillPairOption pair;
  final int strength;

  static Future<void> show(
    BuildContext context, {
    required MatchResult result,
    required SkillPairOption pair,
    required int strength,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.75,
        child: MatchExplainerSheet(
          result: result,
          pair: pair,
          strength: strength,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mySkills = ref.watch(mySkillsProvider).value ?? const <UserSkill>[];
    final myWanted = {
      for (final s in mySkills)
        if (s.kind == SkillKind.wanted) s.skillId: s,
    };
    // Their desired level for the skill I teach.
    final theirWanted = {
      for (final s in result.candidate.wanted) s.skillId: s,
    };

    final learnDirection = _explain(
      context: context,
      skillName: pair.receiveSkill.skillNameUpper,
      providerLevel: pair.receiveSkill.level,
      desiredLevel: myWanted[pair.receiveSkill.skillId]?.level,
      providerLabel: result.candidate.profile.name,
      consumerLabel: 'you',
    );
    final teachDirection = _explain(
      context: context,
      skillName: pair.teachSkill.skillNameUpper,
      providerLevel: pair.teachSkill.level,
      desiredLevel: theirWanted[pair.teachSkill.skillId]?.level,
      providerLabel: 'you',
      consumerLabel: result.candidate.profile.name,
    );

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome,
                  color: AppTheme.primaryColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Why we matched you',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          Text(
            'SkillSwap pairs people reciprocally: ${result.candidate.profile.name} '
            'teaches something you want, and you teach something they want. '
            'The strength score measures how well the levels line up.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 16),
          // Strength summary.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: AppGradients.brand,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Text('$strength% match',
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: strength / 100),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      backgroundColor: Colors.white24,
                      valueColor:
                          const AlwaysStoppedAnimation(Color(0xFFE9C6FF)),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text('70 base points + ${pair.points} compatibility points',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.9))),
              ],
            ),
          ),
          const SizedBox(height: 16),
          learnDirection,
          const SizedBox(height: 12),
          teachDirection,
          const SizedBox(height: 16),
          if (result.pairs.length > 1) ...[
            Text('Other valid combinations',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final p in result.pairs)
              if (p != pair)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.swap_horiz, size: 18),
                  title: Text(
                      '${p.teachSkill.skillNameUpper} ↔ ${p.receiveSkill.skillNameUpper}',
                      style: const TextStyle(fontSize: 13)),
                  trailing: Text(
                      '${(70 + p.points).clamp(0, 100)}%',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13)),
                ),
          ],
        ],
      ),
    );
  }

  Widget _explain({
    required BuildContext context,
    required String skillName,
    required SkillLevel providerLevel,
    SkillLevel? desiredLevel,
    required String providerLabel,
    required String consumerLabel,
  }) {
    final points = desiredLevel == null
        ? null
        : MatchingEngine.levelCompatibilityPoints(providerLevel, desiredLevel);
    final verdict = switch (points) {
      30 => 'above what was asked — great for deep learning',
      25 => 'one level above the ask',
      20 => 'exactly the level that was asked for',
      10 => 'below the ask — expect to cover gaps together',
      _ => 'levels line up',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                  providerLabel == 'you'
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                  size: 16,
                  color: AppTheme.primaryColor),
              const SizedBox(width: 6),
              Text(
                providerLabel == 'you'
                    ? 'You teach $skillName'
                    : '$providerLabel teaches $skillName',
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const Spacer(),
              if (points != null)
                Text('+$points pts',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: AppTheme.primaryColor)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            desiredLevel == null
                ? '$providerLabel offers it at ${providerLevel.label} level.'
                : '$providerLabel offers ${providerLevel.label}; '
                    '$consumerLabel wanted ${desiredLevel.label} → $verdict.',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }
}
