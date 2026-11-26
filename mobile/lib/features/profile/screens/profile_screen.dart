import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/ui_kit.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/models/skill.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';
import '../../chat/screens/inbox_screen.dart' show userProfileProvider;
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
  bool _showAllReviews = false;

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
        appBar: AppBar(
          leading: isMe
              ? null
              : BackButton(
                  onPressed: () =>
                      context.canPop() ? context.pop() : context.go('/explore'),
                ),
          title: const Text('Profile'),
        ),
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
    final savedUids =
        ref.watch(savedProfilesProvider).value ?? const <String>{};
    final reviews = ref.watch(userReviewsProvider(uid)).value ?? const [];
    final double? dynamicRating;
    if (reviews.isNotEmpty) {
      final sum = reviews.fold<int>(0, (acc, r) => acc + r.rating);
      dynamicRating = sum / reviews.length;
    } else {
      dynamicRating = profile.averageRating;
    }

    final trust = TrustMetrics.compute(
      receivedTotal: profile.receivedRequestCount,
      acceptedTotal: profile.acceptedRequestCount,
      completedTotal: profile.completedExchanges,
      participationTotal: profile.receivedRequestCount,
      averageRating: dynamicRating,
    );
    final completion = ProfileCompletion.percent(
      hasPhoto: profile.hasPhoto,
      hasBio: profile.bio.trim().isNotEmpty,
      hasLocation: profile.location.trim().isNotEmpty,
      offeredSkillCount: profile.offeredCount,
      wantedSkillCount: profile.wantedCount,
      hasLanguages: profile.languages.isNotEmpty,
      hasSessionPreferences: profile.preferredDays.isNotEmpty ||
          profile.preferredTimes.isNotEmpty,
    );

    return Scaffold(
      appBar: AppBar(
        leading: isMe
            ? null
            : BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/explore'),
              ),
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
              icon: const Icon(Icons.settings_outlined),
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
          FadeIn(
              child: ProfileHeader(
            profile: profile,
            trust: trust,
            dynamicRating: dynamicRating,
            isSelf: isMe,
          )),
          if (isMe) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => context.push('/profile/edit'),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit profile',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            if (completion < 100) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded,
                              size: 16,
                              color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Profile completion',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                          ),
                          const Spacer(),
                          Text(
                            '$completion%',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color:
                                      Theme.of(context).colorScheme.primary,
                                ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: completion / 100,
                          minHeight: 6,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.12),
                          valueColor: AlwaysStoppedAnimation<Color>(
                              Theme.of(context).colorScheme.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
          const SizedBox(height: 24),
          FadeIn(
            delay: const Duration(milliseconds: 60),
            child: _aboutSection(context, profile, isMe: isMe),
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
                      title: isMe ? 'Skills I Offer' : 'Skills Offered',
                      subtitle: 'Skills shared with peers',
                      icon: Icons.handshake_outlined,
                      skills: offered,
                      emptyHint: 'Add skills you want to offer.',
                      isMe: isMe,
                      tabIndex: 0,
                    ),
                    const SizedBox(height: 14),
                    _skillSection(
                      context,
                      title: isMe ? 'Skills I Want' : 'Skills Wanted',
                      subtitle: 'Skills you want to learn from peers',
                      icon: Icons.auto_awesome_outlined,
                      skills: wanted,
                      emptyHint: 'Add skills you want to learn.',
                      isMe: isMe,
                      tabIndex: 1,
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
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  backgroundColor: AppTheme.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                label: Text(
                  'Message ${profile.name.split(' ').first}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                onPressed: () => context.push('/chat/$uid'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ sections

  Widget _aboutSection(
      BuildContext context, UserProfile profile,
      {required bool isMe}) {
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
                if (hasBio)
                  Text(
                    profile.bio,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  )
                else
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.edit_note_rounded,
                            size: 32,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isMe
                                ? 'No bio added yet.\nTap Edit profile to share about yourself.'
                                : 'No bio added yet.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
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
                if (profile.languages.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.translate_rounded,
                          size: 16, color: theme.colorScheme.primary),
                      const SizedBox(width: 6),
                      Text('Languages',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: profile.languages.entries.map((entry) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary
                              .withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.2)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(entry.key,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(fontWeight: FontWeight.w600)),
                            Text(' · ${entry.value}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.6))),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
                if (profile.preferredDays.isNotEmpty ||
                    profile.preferredTimes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded,
                          size: 16, color: theme.colorScheme.primary),
                      const SizedBox(width: 6),
                      Text('Session Availability',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (profile.preferredDays.isNotEmpty) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Days',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: profile.preferredDays.map((d) {
                              const dayNames = {
                                1: 'Mon',
                                2: 'Tue',
                                3: 'Wed',
                                4: 'Thu',
                                5: 'Fri',
                                6: 'Sat',
                                7: 'Sun',
                              };
                              final dayName = dayNames[d] ?? '';
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: theme.colorScheme.outlineVariant
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Text(
                                  dayName,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (profile.preferredDays.isNotEmpty &&
                      profile.preferredTimes.isNotEmpty)
                    const SizedBox(height: 8),
                  if (profile.preferredTimes.isNotEmpty) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Times',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: profile.preferredTimes.map((t) {
                              final label = t.isEmpty
                                  ? ''
                                  : '${t[0].toUpperCase()}${t.substring(1)}';
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                if (profile.socialLinks.values
                    .any((v) => v.trim().isNotEmpty)) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(Icons.link_rounded,
                          size: 16, color: theme.colorScheme.primary),
                      const SizedBox(width: 6),
                      Text('Links & Portfolio',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if ((profile.socialLinks['portfolio'] ?? '')
                          .trim()
                          .isNotEmpty)
                        _SocialPill(
                          label: 'Portfolio',
                          icon: Icons.language_rounded,
                          url: profile.socialLinks['portfolio']!,
                        ),
                      if ((profile.socialLinks['linkedin'] ?? '')
                          .trim()
                          .isNotEmpty)
                        _SocialPill(
                          label: 'LinkedIn',
                          icon: Icons.work_outline_rounded,
                          url: profile.socialLinks['linkedin']!,
                        ),
                      if ((profile.socialLinks['github'] ?? '')
                          .trim()
                          .isNotEmpty)
                        _SocialPill(
                          label: 'GitHub',
                          icon: Icons.code_rounded,
                          url: profile.socialLinks['github']!,
                        ),
                      if ((profile.socialLinks['twitter'] ?? '')
                          .trim()
                          .isNotEmpty)
                        _SocialPill(
                          label: 'Twitter / X',
                          icon: Icons.alternate_email_rounded,
                          url: profile.socialLinks['twitter']!,
                        ),
                    ],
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

              final displayed =
                  _showAllReviews ? reviews : reviews.take(3).toList();
              final avgRating = reviews.fold<int>(0, (acc, r) => acc + r.rating) /
                  reviews.length;

              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        const Icon(Icons.star_rounded,
                            color: Color(0xFFF59E0B), size: 20),
                        const SizedBox(width: 6),
                        Text(
                          avgRating.toStringAsFixed(1),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '•  ${reviews.length} ${reviews.length == 1 ? 'review' : 'reviews'}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.6),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final r in displayed) ...[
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
                  if (reviews.length > 3)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Center(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            side: BorderSide(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              _showAllReviews = !_showAllReviews;
                            });
                          },
                          icon: Icon(
                            _showAllReviews
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _showAllReviews
                                ? 'Show less'
                                : 'Show all ${reviews.length} reviews',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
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
    int tabIndex = 0,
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
                        onPressed: () => context.push(
                          '/profile/skills?tab=${tabIndex == 1 ? 'wanted' : 'offered'}',
                        ),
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
                            label: skill.displayLabel, level: skill.level),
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

class _SocialPill extends StatelessWidget {
  const _SocialPill({
    required this.label,
    required this.icon,
    required this.url,
  });

  final String label;
  final IconData icon;
  final String url;

  Future<void> _launch(BuildContext context) async {
    var raw = url.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri != null) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        if (context.mounted) {
          showAppMessage(context, 'Could not open link: $raw');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ActionChip(
      avatar: Icon(icon, size: 15, color: theme.colorScheme.primary),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      visualDensity: VisualDensity.compact,
      onPressed: () => _launch(context),
    );
  }
}
