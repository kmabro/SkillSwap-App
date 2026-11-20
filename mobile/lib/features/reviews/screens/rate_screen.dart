import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/widgets/states.dart';
import '../../../domain/enums.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/repository_providers.dart';

class RateScreen extends ConsumerStatefulWidget {
  const RateScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends ConsumerState<RateScreen> {
  int _rating = 0;
  final _feedback = TextEditingController();
  bool _submitting = false;
  bool _alreadyRated = false;
  bool _checked = false;

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating < 1 || _submitting) return;
    final myUid = ref.read(currentUidProvider);
    if (myUid == null) return;

    setState(() => _submitting = true);
    try {
      await ref.read(reviewsRepositoryProvider).submitReview(
            requestId: widget.requestId,
            myUid: myUid,
            rating: _rating,
            feedback: _feedback.text.trim(),
          );
      if (mounted) {
        showAppMessage(context, 'Thanks for the review!');
        context.go('/requests');
      }
    } catch (e) {
      if (mounted) showAppError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider);
    final request = ref.watch(requestProvider(widget.requestId));

    return Scaffold(
      appBar: AppBar(title: const Text('Rate your exchange')),
      body: request.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (request) {
          if (request == null) {
            return const EmptyState(
                icon: Icons.search_off, title: 'Exchange not found');
          }
          if (!_checked) {
            _checked = true;
            Future.microtask(() async {
              final mine = await ref
                  .read(reviewsRepositoryProvider)
                  .myReviewForRequest(widget.requestId, myUid ?? '');
              if (mine != null && mounted) {
                setState(() => _alreadyRated = true);
              }
            });
          }
          final other = request.senderUid == myUid
              ? request.receiverName
              : request.senderName;

          if (_alreadyRated) {
            return const EmptyState(
              icon: Icons.done_all,
              title: 'Already reviewed',
              message: 'You can review each exchange once.',
            );
          }
          if (request.status != RequestStatus.completed) {
            return const EmptyState(
              icon: Icons.hourglass_empty,
              title: 'Not completed yet',
              message: 'You can rate after the exchange is completed.',
            );
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('How was exchanging with $other?',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final value = i + 1;
                  return IconButton(
                    iconSize: 44,
                    icon: Icon(
                      value <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                    ),
                    onPressed: () => setState(() => _rating = value),
                  );
                }),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _feedback,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Share your experience (optional)',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitting || _rating == 0 ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Submit review'),
              ),
            ],
          );
        },
      ),
    );
  }
}

final requestProvider =
    FutureProvider.autoDispose.family<ExchangeRequest?, String>((ref, id) {
  return ref.read(requestsRepositoryProvider).getRequest(id);
});
