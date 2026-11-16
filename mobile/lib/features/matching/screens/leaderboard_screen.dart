import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/haptics.dart';
import '../../../core/widgets/branded_loader.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/models/user_profile.dart';
import '../../../services/repository_providers.dart';

/// Community leaderboard, built only from public profile fields.
///
/// Security rules let regular users read `users` documents but not other
/// people's exchange requests, so both boards derive from a single query:
/// users ordered by `completedExchanges` desc, limit 50 (exactly what the
/// existing [topUsersProvider] runs — a single-field order, no composite
/// index). "Top rated" is then a client-side view of that same snapshot.
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabs.indexIsChanging) Haptics.selection();
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Leaderboard'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Top exchangers'),
            Tab(text: 'Top rated'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _BoardView(byExchanges: true),
          _BoardView(byExchanges: false),
        ],
      ),
    );
  }
}

class _BoardView extends ConsumerWidget {
  const _BoardView({required this.byExchanges});

  /// True → rank by completed exchanges; false → rank by average rating.
  final bool byExchanges;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(topUsersProvider);
    return users.when(
      loading: () => const SkeletonList(itemCount: 8),
      error: (e, _) => ErrorView(
        error: e,
        onRetry: () => ref.invalidate(topUsersProvider),
      ),
      data: (snapshot) {
        final me = ref.watch(meProvider).value;
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(topUsersProvider),
          child: _boardBody(context, snapshot, me),
        );
      },
    );
  }

  Widget _boardBody(
      BuildContext context, List<UserProfile> snapshot, UserProfile? me) {
    final rated = snapshot
        .where((u) => u.ratingCount >= 3 && u.averageRating != null)
        .toList()
      ..sort((a, b) {
        final byRating =
            b.averageRating!.compareTo(a.averageRating!);
        if (byRating != 0) return byRating;
        final byCount = b.ratingCount.compareTo(a.ratingCount);
        if (byCount != 0) return byCount;
        return b.completedExchanges.compareTo(a.completedExchanges);
      });

    final exchangers = snapshot
        .where((u) => u.completedExchanges > 0)
        .toList()
      ..sort((a, b) {
        final byCount = b.completedExchanges.compareTo(a.completedExchanges);
        if (byCount != 0) return byCount;
        // Tie-break on rating; unrated profiles sort last.
        final ra = a.averageRating ?? -1;
        final rb = b.averageRating ?? -1;
        return rb.compareTo(ra);
      });

    final ranked = byExchanges ? exchangers : rated;
    if (ranked.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          EmptyState(
            icon: byExchanges ? Icons.emoji_events_outlined : Icons.star_outline,
            title: byExchanges
                ? 'No exchangers yet'
                : 'Nobody is rated yet',
            message: byExchanges
                ? 'Complete exchanges to claim the first spot!'
                : 'Profiles rated in 3+ reviews will appear here.',
          ),
        ],
      );
    }

    final myUid = me?.uid;
    final iAmRanked =
        myUid != null && ranked.any((u) => u.uid == myUid);
    final pinnedMe = (myUid != null && !iAmRanked) ? me : null;

    return ListView(
      children: [
        const SizedBox(height: 8),
        for (var i = 0; i < ranked.length; i++)
          FadeIn(
            delay: Duration(milliseconds: 30 * (i < 10 ? i : 10)),
            child: _LeaderboardRow(
              profile: ranked[i],
              rank: i + 1,
              byExchanges: byExchanges,
              isMe: ranked[i].uid == myUid,
            ),
          ),
        // My entry when it is not in the fetched top slice. The true
        // global rank cannot be known from a limited query, so the row is
        // shown without a rank number — honest rather than guessed.
        if (pinnedMe != null) ...[
          const Divider(height: 32, indent: 16, endIndent: 16),
          _LeaderboardRow(
            profile: pinnedMe,
            rank: null,
            byExchanges: byExchanges,
            isMe: true,
            pinned: true,
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({
    required this.profile,
    required this.rank,
    required this.byExchanges,
    required this.isMe,
    this.pinned = false,
  });

  final UserProfile profile;
  final int? rank;
  final bool byExchanges;
  final bool isMe;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metric = byExchanges
        ? '${profile.completedExchanges} exchange'
            '${profile.completedExchanges == 1 ? '' : 's'}'
        : '★ ${profile.averageRating?.toStringAsFixed(1) ?? '—'}';

    final trust = TrustMetrics.compute(
      receivedTotal: profile.receivedRequestCount,
      acceptedTotal: profile.acceptedRequestCount,
      completedTotal: profile.completedExchanges,
      participationTotal: profile.receivedRequestCount,
      averageRating: profile.averageRating,
    );

    final medal = switch (rank) {
      1 => '🥇',
      2 => '🥈',
      3 => '🥉',
      _ => null,
    };

    return ListTile(
      tileColor: isMe ? scheme.secondaryContainer : null,
      leading: SizedBox(
        width: 86,
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                medal ?? (rank == null ? '' : '$rank'),
                textAlign: TextAlign.center,
                style: medal != null
                    ? const TextStyle(fontSize: 20)
                    : TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface.withValues(alpha: 0.6)),
              ),
            ),
            const SizedBox(width: 8),
            UserAvatar(profile: profile),
          ],
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              profile.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontWeight: isMe ? FontWeight.w800 : FontWeight.w600),
            ),
          ),
          if (pinned)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _miniChip(context, 'You', Icons.person, scheme.primary,
                  scheme.primaryContainer, scheme.onPrimaryContainer),
            )
          else if (trust.isTrustedUser)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: _miniChip(
                  context,
                  'Trusted User',
                  Icons.verified,
                  scheme.primary,
                  scheme.primaryContainer,
                  scheme.onPrimaryContainer),
            ),
        ],
      ),
      subtitle: Text('@${profile.username}'
          '${isMe && !pinned ? ' · This is you' : ''}'),
      trailing: Text(
        metric,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13,
          color: scheme.primary,
        ),
        textAlign: TextAlign.end,
      ),
      onTap: () => context.push('/users/${profile.uid}'),
    );
  }

  Widget _miniChip(BuildContext context, String label, IconData icon,
      Color iconColor, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: iconColor),
          const SizedBox(width: 3),
          Text(label,
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w700, color: foreground)),
        ],
      ),
    );
  }
}
