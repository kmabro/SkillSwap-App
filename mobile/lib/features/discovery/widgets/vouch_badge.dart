import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../services/firebase/firebase_providers.dart';

/// Builds a stable cache key for [vouchCountsProvider].
///
/// The family argument must be a value type that compares equal for the same
/// input, otherwise every rebuild creates a new provider instance and re-opens
/// the Firestore listeners. Sorting makes the key independent of list order.
String vouchKey(Iterable<String> uids) {
  final list = uids.where((u) => u.isNotEmpty).toSet().toList()..sort();
  return list.join(',');
}

/// Endorsement counts for a group of users, batched into as few reads as
/// possible: one `whereIn(toUid)` query per 30 uids (Firestore's limit) instead
/// of one listener per card.
///
/// Key: see [vouchKey]. Value: `{uid: count}` for every uid that has at least
/// one endorsement.
final vouchCountsProvider = StreamProvider.autoDispose
    .family<Map<String, int>, String>((ref, key) {
  final uids = key.isEmpty ? const <String>[] : key.split(',');
  if (uids.isEmpty) return Stream.value(const <String, int>{});

  final db = ref.watch(firebaseBootstrapProvider).firestore;
  final chunks = <List<String>>[];
  for (var i = 0; i < uids.length; i += 30) {
    chunks.add(uids.sublist(i, math.min(i + 30, uids.length)));
  }

  return Stream.multi((controller) {
    final latest = List<Map<String, int>?>.filled(chunks.length, null);
    final subs = <StreamSubscription<dynamic>>[];
    var closed = 0;

    void emit() {
      final merged = <String, int>{};
      for (final part in latest) {
        if (part == null) continue;
        part.forEach((uid, count) => merged[uid] = (merged[uid] ?? 0) + count);
      }
      controller.add(merged);
    }

    for (var i = 0; i < chunks.length; i++) {
      final index = i;
      subs.add(
        db
            .collection('endorsements')
            .where('toUid', whereIn: chunks[index])
            .snapshots()
            .listen(
          (snap) {
            final counts = <String, int>{};
            for (final doc in snap.docs) {
              final to = doc.data()['toUid'] as String? ?? '';
              if (to.isEmpty) continue;
              counts[to] = (counts[to] ?? 0) + 1;
            }
            latest[index] = counts;
            emit();
          },
          onError: controller.addError,
          onDone: () {
            if (++closed == chunks.length) controller.close();
          },
        ),
      );
    }

    controller.onCancel = () {
      for (final sub in subs) {
        sub.cancel();
      }
    };
  });
});

/// "+3 vouched" pill — shown wherever a person card appears so peer
/// endorsements are visible outside the profile page.
class VouchBadge extends StatelessWidget {
  const VouchBadge({
    super.key,
    required this.count,
    this.dense = false,
    this.onLight = true,
  });

  final int count;

  /// Smaller padding/typography for dense rows (match cards, list tiles).
  final bool dense;

  /// True on white cards; false over the violet hero surfaces.
  final bool onLight;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final accent =
        onLight ? AppTheme.primaryColor : const Color(0xFFFFE082);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: onLight ? 0.10 : 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_rounded,
              size: dense ? 11 : 13, color: accent),
          SizedBox(width: dense ? 3 : 4),
          Text(
            '$count vouched',
            style: TextStyle(
              fontSize: dense ? 10 : 11,
              fontWeight: FontWeight.w700,
              color: accent,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Convenience wrapper that fetches a single user's count itself. Prefer
/// batching with [vouchCountsProvider] + [VouchBadge] in lists.
class SelfVouchBadge extends ConsumerWidget {
  const SelfVouchBadge({super.key, required this.uid, this.dense = true});

  final String uid;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count =
        ref.watch(vouchCountsProvider(uid)).value?[uid] ?? 0;
    return VouchBadge(count: count, dense: dense);
  }
}
