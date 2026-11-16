import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/learning_plan.dart';
import '../../../services/repository_providers.dart';

/// Live shared learning log for one exchange
/// (`exchangeRequests/{id}/notes`), oldest first.
final exchangeNotesProvider =
    StreamProvider.autoDispose.family<List<ExchangeNote>, String>(
  (ref, requestId) =>
      ref.watch(requestsRepositoryProvider).watchNotes(requestId),
);
