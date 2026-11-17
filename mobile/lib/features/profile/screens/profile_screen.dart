import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';
import '../../chat/screens/inbox_screen.dart' show userProfileProvider;
import '../../requests/widgets/swap_proposal_sheet.dart';
import '../widgets/endorsements_section.dart';
import '../widgets/profile_header.dart';
import '../widgets/report_block_sheet.dart';
import '../widgets/saved_people.dart';

/// Profile view — own profile when [userId] is null, another user otherwise.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.userId});

  final String? userId;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider);
    final uid = widget.userId ?? myUid;
    if (uid == null) return const Scaffold(body: LoadingView());

    final isMe = uid == myUid;
    final profile = isMe
        ? ref.watch(meProvider).value
        : ref.watch(userProfileProvider(uid)).value;

    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: const [
            SizedBox(height: 8),
            SkeletonProfileHeader(),
            SizedBox(height: 28),
            SkeletonCardList(itemCount: 3),
          ],
        ),
      );
    }

    final skills = ref.watch(userSkillsForProvider(uid));
    final savedUids = ref.watch(savedProfilesProvider).value ?? const <String>{};
    final trust = TrustMetrics.compute(
      receivedTotal: profile.receivedRequestCount,
      acceptedTotal: profile.acceptedRequestCount,
      completedTotal: profile.completedExchanges,
      participationTotal: profile.receivedRequestCount,
      averageRating: profile.averageRating,
    );
    final completion = ProfileCompletion.percent(
      hasPhoto: profile.hasPhoto,
      hasBio: profile.bio.trim().isNotEmpty,
      hasLocation: profile.location.trim().isNotEmpty,
      offeredSkillCount: profile.offeredCount,
      wantedSkillCount: profile.wantedCount,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(isMe ? 'My profile' : profile.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_2),
            tooltip: 'Show QR code',
            onPressed: () => _showQrDialog(profile),
          ),
          if (isMe) ...[
            if (profile.isAdmin)
              IconButton(
                icon: const Icon(Icons.admin_panel_settings_outlined),
                tooltip: 'Admin',
                onPressed: () => context.go('/admin'),
              ),
            IconButton(
              icon: const Icon(Icons.bookmarks_outlined),
              tooltip: 'Saved people',
              onPressed: () => showSavedPeopleSheet(context, ref),
            ),
            IconButton(
              icon: const Icon(Icons.library_add),
              tooltip: 'Add / edit skills',
              onPressed: () => context.push('/profile/skills'),
            ),
            IconButton(
              icon: const Icon(Icons.edit),
              tooltip: 'Edit profile',
              onPressed: () => context.push('/profile/edit'),
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Settings',
              onPressed: () => context.push('/settings'),
            ),
          ] else ...[
            IconButton(
              icon: Icon(
                savedUids.contains(uid)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
              tooltip: savedUids.contains(uid)
                  ? 'Remove from saved'
                  : 'Save profile',
              onPressed: () async {
                try {
                  await ref
                      .read(userRepositoryProvider)
                      .setSaved(myUid!, uid, !savedUids.contains(uid));
                } catch (e) {
                  if (context.mounted) showAppError(context, e);
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.flag_outlined),
              tooltip: 'Report / block',
              onPressed: () => showReportBlockSheet(context, ref, profile),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          FadeIn(child: ProfileHeader(profile: profile, trust: trust)),
          const SizedBox(height: 24),
          FadeIn(
            delay: const Duration(milliseconds: 60),
            child: _aboutSection(context, profile, completion),
          ),
          const SizedBox(height: 20),
          FadeIn(
            delay: const Duration(milliseconds: 100),
            child: _reviewsSection(context, uid),
          ),
          const SizedBox(height: 20),
          FadeIn(
            delay: const Duration(milliseconds: 140),
            child: skills.when(
              loading: () => const SkeletonCardList(itemCount: 2),
              error: (e, _) => ErrorView(error: e),
              data: (list) {
                final offered = list
                    .where((s) => s.kind == SkillKind.offered)
                    .toList();
                final wanted =
                    list.where((s) => s.kind == SkillKind.wanted).toList();
                return Column(
                  children: [
                    _skillSection(
                      context,
                      title: 'Can teach',
                      subtitle: 'Skills shared with partners',
                      icon: Icons.school_outlined,
                      skills: offered,
                      emptyHint: 'Add skills you can teach.',
                      isMe: isMe,
                    ),
                    const SizedBox(height: 14),
                    _skillSection(
                      context,
                      title: 'Wants to learn',
                      subtitle: 'Goals for the next swap',
                      icon: Icons.auto_stories_outlined,
                      skills: wanted,
                      emptyHint: 'Add skills you want to learn.',
                      isMe: isMe,
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          FadeIn(
            delay: const Duration(milliseconds: 180),
            child: EndorsementsSection(uid: uid, isMe: isMe),
          ),
          if (isMe) ...[
            const SizedBox(height: 20),
            FadeIn(
              delay: const Duration(milliseconds: 220),
              child: _recentExchangesSection(context),
            ),
          ],
          if (!isMe) ...[
            const SizedBox(height: 24),
            Padding(
              padding: AppSpacing.page,
              child: Column(
                children: [
                  GradientButton(
                    label: 'Propose Skill Swap',
                    icon: Icons.swap_horiz_rounded,
                    onPressed: () => showSwapProposalSheet(context, ref, profile),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                    label: Text(
                      'Message ${profile.name.split(' ').first}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => context.push('/chat/$uid'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ sections

  Widget _aboutSection(
      BuildContext context, UserProfile profile, int completion) {
    final theme = Theme.of(context);
    final hasBio = profile.bio.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(icon: Icons.person_outline_rounded, title: 'About'),
        Padding(
          padding: AppSpacing.page,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasBio ? profile.bio : 'No bio yet.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: hasBio
                        ? null
                        : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
                if (profile.location.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.place_outlined,
                          size: 16, color: theme.colorScheme.primary),
                      const SizedBox(width: 5),
                      Text(profile.location,
                          style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ],
                if (completion < 100) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('Profile completion',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                          )),
                      const Spacer(),
                      Text('$completion%',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          )),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: completion / 100,
                      minHeight: 6,
                      backgroundColor:
                          theme.colorScheme.primary.withValues(alpha: 0.12),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _reviewsSection(BuildContext context, String uid) {
    final reviewsAsync = ref.watch(userReviewsProvider(uid));
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          icon: Icons.star_rate_rounded,
          title: 'Reviews & Feedback',
          subtitle: 'From completed skill exchanges',
        ),
        Padding(
          padding: AppSpacing.page,
          child: reviewsAsync.when(
            loading: () => const SkeletonCardList(itemCount: 1),
            error: (e, _) => ErrorView(error: e),
            data: (reviews) {
              if (reviews.isEmpty) {
                return AppCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.rate_review_outlined,
                            size: 36,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No reviews yet',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Reviews will appear here after completed exchanges.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (final r in reviews) ...[
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(name: r.fromUserName ?? 'Member', radius: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.fromUserName ?? 'Member',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                    ),
                                    if (r.createdAt != null)
                                      Text(
                                        DateFormat('MMM d, yyyy').format(r.createdAt!),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (int s = 1; s <= 5; s++)
                                    Icon(
                                      s <= r.rating ? Icons.star_rounded : Icons.star_border_rounded,
                                      size: 16,
                                      color: s <= r.rating ? const Color(0xFFF59E0B) : Colors.grey.shade400,
                                    ),
                                ],
                              ),
                            ],
                          ),
                          if (r.feedback.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              r.feedback,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _skillSection(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required List<UserSkill> skills,
    required String emptyHint,
    required bool isMe,
  }) {
    final theme = Theme.of(context);
    final tint = AppTints.brand(theme.brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: AppSpacing.page,
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconPlate(icon: icon, color: tint.color, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleMedium),
                          Text(subtitle, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    if (isMe)
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, size: 22),
                        color: theme.colorScheme.primary,
                        tooltip: 'Add / edit skills',
                        onPressed: () => context.push('/profile/skills'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (skills.isEmpty)
                  Text(
                    emptyHint,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color:
                          theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final skill in skills)
                        SkillChip(
                            label: skill.skillNameUpper, level: skill.level),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Full-screen QR dialog: encodes the profile's custom-scheme deep link
  /// `skillswap:///user/<uid>` — scanning it on a phone with the app
  /// installed opens the profile directly in the app.
  Future<void> _showQrDialog(UserProfile profile) {
    final link = 'skillswap:///user/${profile.uid}';
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor:
            Theme.of(dialogContext).scaffoldBackgroundColor,
        child: Scaffold(
          appBar: AppBar(
            title: Text('Share ${profile.name}'),
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close',
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // QR codes need a light background to scan reliably.
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Theme.of(dialogContext)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.12),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: QrImageView(
                      data: link,
                      version: QrVersions.auto,
                      size: 240,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    profile.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(dialogContext)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text('@${profile.username}',
                      style: Theme.of(dialogContext).textTheme.bodyMedium),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: () => Share.share(
                      link,
                      subject: 'SkillSwap — ${profile.name} (@${profile.username})',
                    ),
                    icon: const Icon(Icons.share),
                    label: const Text('Share profile link'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Web user_profile "Recent Exchanges" parity: the last finished
  /// exchanges with the final skill pair and partner. Only on the own
  /// profile — security rules keep other users' requests private.
  Widget _recentExchangesSection(BuildContext context) {
    final theme = Theme.of(context);
    final incoming = ref.watch(incomingRequestsProvider).value ?? const [];
    final outgoing = ref.watch(outgoingRequestsProvider).value ?? const [];
    final completed = ref.watch(completedRequestsProvider).value ?? const [];
    final myUid = ref.watch(currentUidProvider);
    final recent = [...incoming, ...outgoing, ...completed]
        .where((r) =>
            r.status == RequestStatus.completed ||
            r.status == RequestStatus.terminated)
        .toList()
      ..sort((a, b) => (b.sessionCompletedAt ?? b.updatedAt ?? DateTime(2000))
          .compareTo(
              a.sessionCompletedAt ?? a.updatedAt ?? DateTime(2000)));
    final rows = recent.take(5).toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    final successTint = AppTints.success(theme.brightness);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
            icon: Icons.history_rounded, title: 'Recent exchanges'),
        Padding(
          padding: AppSpacing.page,
          child: AppCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
            child: Column(
              children: [
                for (final r in rows)
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10),
                    dense: true,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    onTap: () => context.push('/requests/${r.id}'),
                    leading: Icon(
                      r.status == RequestStatus.completed
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: r.status == RequestStatus.completed
                          ? successTint.color
                          : theme.colorScheme.onSurface
                              .withValues(alpha: 0.35),
                    ),
                    title: Text(
                      '${r.effectiveOfferedSkillName} ⇄ '
                      '${r.effectiveRequestedSkillName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    subtitle: Text(
                      'with @${r.senderUid == myUid ? r.receiverName : r.senderName}'
                      ' · ${DateFormat('d MMM').format((r.sessionCompletedAt ?? r.updatedAt ?? DateTime.now()).toLocal())}',
                    ),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
