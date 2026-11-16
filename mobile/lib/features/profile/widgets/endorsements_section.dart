import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/endorsement.dart';
import '../../../domain/models/skill.dart';
import '../../../services/repository_providers.dart';

/// Live endorsements received by a user, grouped per skill:
/// `Map<skillId, List<Endorsement>>`.
final endorsementsForUserProvider = StreamProvider.autoDispose
    .family<Map<String, List<Endorsement>>, String>((ref, uid) {
  return ref
      .watch(endorsementsRepositoryProvider)
      .watchForUser(uid)
      .map((list) {
    final grouped = <String, List<Endorsement>>{};
    for (final e in list) {
      (grouped[e.skillId] ??= []).add(e);
    }
    return grouped;
  });
});

/// Whether I can endorse this person (a completed exchange exists between
/// us) — evaluated once per profile visit.
final canEndorseProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, otherUid) async {
  final myUid = ref.watch(currentUidProvider);
  if (myUid == null || myUid == otherUid) return false;
  return ref
      .watch(endorsementsRepositoryProvider)
      .hasCompletedExchange(myUid, otherUid);
});

/// Profile section: endorsement badges per taught skill, plus (for eligible
/// exchange partners) tap-to-endorse chips.
class EndorsementsSection extends ConsumerStatefulWidget {
  const EndorsementsSection({
    super.key,
    required this.uid,
    required this.isMe,
  });

  final String uid;
  final bool isMe;

  @override
  ConsumerState<EndorsementsSection> createState() =>
      _EndorsementsSectionState();
}

class _EndorsementsSectionState extends ConsumerState<EndorsementsSection> {
  final _endorsing = <String>{};

  Future<void> _endorse(
      {required String skillId, required String skillName}) async {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null || _endorsing.contains(skillId)) return;
    // Confirm the completed exchange to carry its id for the rules check.
    final repo = ref.read(endorsementsRepositoryProvider);
    setState(() => _endorsing.add(skillId));
    try {
      final requestId = await repo.findCompletedRequestId(myUid, widget.uid);
      if (requestId == null) {
        if (mounted) {
          showAppMessage(context, 'Endorsements unlock after a completed '
              'exchange together.');
        }
        return;
      }
      final me = ref.read(meProvider).value;
      await repo.endorse(
        fromUid: myUid,
        fromName: me?.name ?? 'Member',
        toUid: widget.uid,
        skillId: skillId,
        skillNameUpper: skillName,
        exchangeRequestId: requestId,
      );
      if (mounted) {
        showAppMessage(context, 'Endorsed $skillName 👍');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _endorsing.remove(skillId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = ref.watch(endorsementsForUserProvider(widget.uid));
    final canEndorse = widget.isMe
        ? const AsyncValue.data(false)
        : ref.watch(canEndorseProvider(widget.uid));
    final offeredSkills = [
      for (final skill
          in ref.watch(userSkillsForProvider(widget.uid)).value ??
              const <UserSkill>[])
        if (skill.kind == SkillKind.offered)
          (skillId: skill.skillId, skillNameUpper: skill.skillNameUpper),
    ];

    final hasAny = (grouped.value ?? const {}).isNotEmpty ||
        (canEndorse.value ?? false);
    if (!hasAny) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          icon: Icons.thumb_up_alt_outlined,
          title: 'Skill endorsements',
          subtitle: 'Vouched by exchange partners',
        ),
        Padding(
          padding: AppSpacing.page,
          child: AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                grouped.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                  error: (e, _) => Text('$e',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12)),
                  data: (bySkill) {
                    final items = <Widget>[];
                    for (final skill in offeredSkills) {
                      final endorsements = bySkill[skill.skillId] ?? const [];
                      if (endorsements.isNotEmpty) {
                        final names = endorsements
                            .map((e) =>
                                e.fromName.isNotEmpty ? e.fromName : 'A partner')
                            .join(', ');
                        items.add(Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer
                                .withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.verified,
                                  size: 15, color: AppTheme.successColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${skill.skillNameUpper} — ${endorsements.length} '
                                  'endorsement${endorsements.length == 1 ? '' : 's'} '
                                  '($names)',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                        ));
                      } else if ((canEndorse.value ?? false) && !widget.isMe) {
                        items.add(Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              minimumSize: const Size(0, 32),
                            ),
                            onPressed: _endorsing.contains(skill.skillId)
                                ? null
                                : () => _endorse(
                                    skillId: skill.skillId,
                                    skillName: skill.skillNameUpper),
                            icon: _endorsing.contains(skill.skillId)
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.thumb_up_alt_outlined,
                                    size: 14),
                            label: Text('Endorse ${skill.skillNameUpper}',
                                style: const TextStyle(fontSize: 12.5)),
                          ),
                        ));
                      }
                    }
                    if (items.isEmpty) {
                      return Text(
                        'Complete an exchange together to unlock endorsements.',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.55)),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: items,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
