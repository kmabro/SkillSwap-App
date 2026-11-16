import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/fade_in.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/models/app_notification.dart';
import '../../../services/repository_providers.dart';

/// Admin → Feedback: browse every submitted review, filter by rating or
/// username/text, expand long reviews and delete them (web panel parity).
class AdminFeedbackScreen extends ConsumerStatefulWidget {
  const AdminFeedbackScreen({super.key});

  @override
  ConsumerState<AdminFeedbackScreen> createState() =>
      _AdminFeedbackScreenState();
}

enum _RatingFilter { all, low, neutral, high }

class _AdminFeedbackScreenState extends ConsumerState<AdminFeedbackScreen> {
  static const _expandBreakpoint = 140;

  final _search = TextEditingController();
  String _query = '';
  _RatingFilter _ratingFilter = _RatingFilter.all;
  final Set<String> _expanded = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matchesRating(Review review) => switch (_ratingFilter) {
        _RatingFilter.all => true,
        _RatingFilter.low => review.rating <= 2,
        _RatingFilter.neutral => review.rating == 3,
        _RatingFilter.high => review.rating >= 4,
      };

  bool _matchesQuery(Review review, String toUserName) {
    if (_query.isEmpty) return true;
    final from = (review.fromUserName ?? '').toLowerCase();
    return from.contains(_query) ||
        toUserName.toLowerCase().contains(_query) ||
        review.feedback.toLowerCase().contains(_query);
  }

  Future<void> _delete(Review review, String toUserName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this review?'),
        content: Text(
            '${review.fromUserName ?? 'A user'} → $toUserName '
            '(${review.rating}/5) will be permanently removed and the '
            'recipient\'s average rating recalculated.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(adminRepositoryProvider).deleteReview(review.documentId);
      if (mounted) showAppMessage(context, 'Review deleted.');
    } catch (e) {
      if (mounted) showAppError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = ref.watch(adminReviewsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Feedback')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _search,
              decoration: const InputDecoration(
                labelText: 'Search by username or review text',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Wrap(
              spacing: 8,
              children: [
                for (final filter in _RatingFilter.values)
                  ChoiceChip(
                    label: Text(switch (filter) {
                      _RatingFilter.all => 'All ratings',
                      _RatingFilter.low => 'Low (1-2)',
                      _RatingFilter.neutral => 'Neutral (3)',
                      _RatingFilter.high => 'High (4-5)',
                    }),
                    selected: _ratingFilter == filter,
                    onSelected: (_) => setState(() => _ratingFilter = filter),
                  ),
              ],
            ),
          ),
          Expanded(
            child: reviews.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                error: e,
                onRetry: () => ref.invalidate(adminReviewsProvider),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return const EmptyState(
                    icon: Icons.reviews_outlined,
                    title: 'No feedback yet',
                    message: 'Reviews submitted after completed exchanges '
                        'will appear here.',
                  );
                }
                if (!list.any(_matchesRating)) {
                  return const EmptyState(
                    icon: Icons.filter_alt_off_outlined,
                    title: 'No reviews match',
                    message: 'No reviews fall inside the selected rating '
                        'bucket. Try a different filter.',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 12),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final review = list[i];
                    final toUser =
                        ref.watch(adminUserByIdProvider(review.toUid)).value;
                    final toName = toUser?.name ?? 'Unknown user';
                    if (!_matchesRating(review) ||
                        !_matchesQuery(review, toName)) {
                      return const SizedBox.shrink();
                    }
                    return FadeIn(
                      delay: Duration(milliseconds: 25 * (i % 8)),
                      child: _reviewCard(context, review, toName),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewCard(BuildContext context, Review review, String toName) {
    final ratingColor = review.rating <= 2
        ? Colors.redAccent
        : review.rating == 3
            ? Colors.amber.shade800
            : Colors.green;
    final isLong = review.feedback.length > _expandBreakpoint;
    final expanded = _expanded.contains(review.documentId);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${review.fromUserName ?? 'Unknown user'} → $toName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                if (review.sentimentFlag)
                  const Padding(
                    padding: EdgeInsets.only(right: 6),
                    child: Tooltip(
                      message:
                          'AI flagged this feedback as harsh; author sent it '
                          'anyway',
                      child: Icon(Icons.warning_amber_rounded,
                          size: 17, color: Colors.orange),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: ratingColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${review.rating}/5',
                    style: TextStyle(
                        color: ratingColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            if (review.feedback.isNotEmpty) ...[
              const SizedBox(height: 6),
              GestureDetector(
                onTap: isLong
                    ? () => setState(() {
                          if (expanded) {
                            _expanded.remove(review.documentId);
                          } else {
                            _expanded.add(review.documentId);
                          }
                        })
                    : null,
                child: Text(
                  review.feedback,
                  maxLines: expanded ? null : 3,
                  overflow:
                      expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              if (isLong)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact),
                    onPressed: () => setState(() {
                          if (expanded) {
                            _expanded.remove(review.documentId);
                          } else {
                            _expanded.add(review.documentId);
                          }
                        }),
                    child: Text(expanded ? 'Show less' : 'Show more'),
                  ),
                ),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _formatTimestamp(review.createdAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete review',
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.redAccent),
                  onPressed: () => _delete(review, toName),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime? d) => d == null
      ? ''
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
}
