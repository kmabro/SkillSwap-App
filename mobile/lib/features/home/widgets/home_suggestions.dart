import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/logic/matching_engine.dart';
import '../../../services/repository_providers.dart';
import '../../discovery/widgets/vouch_badge.dart';
import '../../matching/controllers/matches_controller.dart';

/// "Next session" hero card: the soonest confirmed/proposed session across the
/// user's exchanges, with a live countdown and a one-tap Join.
///
/// Renders nothing when there is no upcoming session, so it never pushes the
/// rest of the dashboard down for people who have not scheduled anything.
class NextSessionCard extends ConsumerWidget {
  const NextSessionCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(nextSessionProvider);
    if (session == null) return const SizedBox.shrink();

    final scheduled = session.sessionScheduledFor!;
    final confirmed = session.sessionConfirmedAt != null;
    final isSender = session.senderUid == ref.watch(currentUidProvider);
    final partnerName = isSender ? session.receiverName : session.senderName;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        decoration: BoxDecoration(
          gradient: AppGradients.brand,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.32),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              // Soft light bloom in the corner — depth without noise.
              Positioned(
                right: -40,
                top: -50,
                child: Container(
                  width: 160,
                  height: 160,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.videocam_rounded,
                                  size: 12, color: Colors.white),
                              const SizedBox(width: 4),
                              Text(
                                confirmed ? 'NEXT SESSION' : 'PROPOSED SESSION',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (!confirmed)
                          Text('awaiting confirmation',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.white.withValues(alpha: 0.8))),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _LiveCountdown(at: scheduled),
                              const SizedBox(height: 2),
                              Text(
                                DateFormat('EEE d MMM · HH:mm')
                                    .format(scheduled.toLocal()),
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppTheme.primaryColor,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () =>
                              context.push('/sessions/${session.id}/enter'),
                          icon: const Icon(Icons.login_rounded, size: 17),
                          label: const Text('Join',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.person_outline,
                            size: 14, color: Colors.white70),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            partnerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                              color: Colors.white54, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            isSender
                                ? '${session.effectiveOfferedSkillName} → '
                                    '${session.effectiveRequestedSkillName}'
                                : '${session.effectiveRequestedSkillName} → '
                                    '${session.effectiveOfferedSkillName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live "in 2h 14m" text. Isolated in its own stateful widget so the per-second
/// ticker repaints one Text, not the whole dashboard.
class _LiveCountdown extends StatefulWidget {
  const _LiveCountdown({required this.at});

  final DateTime at;

  @override
  State<_LiveCountdown> createState() => _LiveCountdownState();
}

class _LiveCountdownState extends State<_LiveCountdown> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.at.difference(DateTime.now());
    final label = remaining.isNegative || remaining.inSeconds < 60
        ? 'Starting now'
        : remaining.inDays >= 1
            ? 'in ${remaining.inDays}d ${remaining.inHours % 24}h'
            : remaining.inHours >= 1
                ? 'in ${remaining.inHours}h ${remaining.inMinutes % 60}m'
                : 'in ${remaining.inMinutes}m';

    return Text(
      label,
      style: const TextStyle(
        fontSize: 26,
        height: 1.1,
        fontWeight: FontWeight.w800,
        color: Colors.white,
        letterSpacing: -0.4,
      ),
    );
  }
}

/// "Suggested for you" — the top three reciprocal matches with a one-tap send.
///
/// The matching engine already ranks candidates by strength; this surfaces the
/// best three where the user actually is (the dashboard) instead of hiding
/// them behind the Matches tab.
class HomeMatchSuggestions extends ConsumerWidget {
  const HomeMatchSuggestions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(homeSuggestionsProvider);

    return suggestions.maybeWhen(
      data: (matches) {
        if (matches.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Suggested for you',
              subtitle: 'Reciprocal swaps picked for your skills',
              icon: Icons.auto_awesome,
              actionLabel: 'See all',
              onAction: () => context.push('/matches'),
            ),
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: matches.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) =>
                    _SuggestionCard(result: matches[i]),
              ),
            ),
          ],
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

class _SuggestionCard extends ConsumerStatefulWidget {
  const _SuggestionCard({required this.result});

  final MatchResult result;

  @override
  ConsumerState<_SuggestionCard> createState() => _SuggestionCardState();
}

class _SuggestionCardState extends ConsumerState<_SuggestionCard> {
  bool _sending = false;
  bool _sent = false;

  Future<void> _send() async {
    if (_sending || _sent) return;
    final pair = widget.result.pairs.first;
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
    setState(() {
      _sending = false;
      _sent = error == null || error == kRequestQueuedMessage;
    });
    showAppMessage(
      context,
      error ?? 'Request sent to ${widget.result.candidate.profile.name}!',
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.result.candidate.profile;
    final pair = widget.result.pairs.first;
    final theme = Theme.of(context);

    return SizedBox(
      width: 258,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.12),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                UserAvatar(profile: profile, radius: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      Text(
                        '@${profile.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6)),
                      ),
                    ],
                  ),
                ),
                SelfVouchBadge(uid: profile.uid),
              ],
            ),
            const SizedBox(height: 12),
            _SwapLine(
              icon: Icons.south_west_rounded,
              label: 'You learn',
              value: pair.receiveSkill.skillNameUpper,
              tint: AppTheme.successColor,
            ),
            const SizedBox(height: 6),
            _SwapLine(
              icon: Icons.north_east_rounded,
              label: 'You teach',
              value: pair.teachSkill.skillNameUpper,
              tint: AppTheme.primaryColor,
            ),
            const Spacer(),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    gradient: AppGradients.brand,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${widget.result.strength}% match',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 34,
                  child: _sent
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.successColor
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_circle,
                                  size: 15, color: AppTheme.successColor),
                              SizedBox(width: 5),
                              Text('Sent',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.successColor)),
                            ],
                          ),
                        )
                      : FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          onPressed: _sending ? null : _send,
                          child: _sending
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Send',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800)),
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SwapLine extends StatelessWidget {
  const _SwapLine({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, size: 12, color: tint),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6))),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
