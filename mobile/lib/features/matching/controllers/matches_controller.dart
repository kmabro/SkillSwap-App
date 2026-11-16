import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/enums.dart';
import '../../../domain/logic/matching_engine.dart';
import '../../../domain/models/skill.dart';
import '../../../services/offline/offline_queue.dart';
import '../../../services/repository_providers.dart';

class MatchFiltersState {
  const MatchFiltersState({
    this.availableOnly = false,
    this.skillQuery = '',
    this.category = '',
    this.level,
    this.sort = SortOption.best,
  });

  final bool availableOnly;
  final String skillQuery;
  final String category;
  final SkillLevel? level;
  final SortOption sort;

  MatchFilters toDomain() => MatchFilters(
        availableOnly: availableOnly,
        skillQuery: skillQuery,
        category: category,
        level: level,
        sort: sort,
      );

  MatchFiltersState copyWith({
    bool? availableOnly,
    String? skillQuery,
    String? category,
    SkillLevel? level,
    bool clearLevel = false,
    SortOption? sort,
  }) {
    return MatchFiltersState(
      availableOnly: availableOnly ?? this.availableOnly,
      skillQuery: skillQuery ?? this.skillQuery,
      category: category ?? this.category,
      level: clearLevel ? null : (level ?? this.level),
      sort: sort ?? this.sort,
    );
  }
}

class MatchesController extends FamilyAsyncNotifier<
    List<MatchResult>, MatchFiltersState> {
  @override
  Future<List<MatchResult>> build(MatchFiltersState filters) async {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return const [];
    return ref
        .watch(matchingRepositoryProvider)
        .computeMatches(myUid: uid, filters: filters.toDomain());
  }
}

final matchesProvider = AsyncNotifierProvider.family<MatchesController,
    List<MatchResult>, MatchFiltersState>(MatchesController.new);

/// Filter state holder (drives the family provider).
final matchFiltersProvider =
    StateProvider<MatchFiltersState>((ref) => const MatchFiltersState());

/// Sends an exchange request from a match card; returns error text or null.
Future<String?> sendExchangeRequest(
  WidgetRef ref,
  String receiverUid, {
  required String teachSkillId,
  required String teachSkillName,
  required String receiveSkillId,
  required String receiveSkillName,
}) async {
  final uid = ref.read(currentUidProvider);
  if (uid == null) return 'You are not signed in.';
  try {
    final receiver =
        await ref.read(userRepositoryProvider).getUser(receiverUid);
    if (receiver == null) return 'User not found.';
    await ref.read(requestsRepositoryProvider).sendRequest(
          myUid: uid,
          receiver: receiver,
          offeredSkill: _synthetic(teachSkillId, teachSkillName),
          requestedSkill: _synthetic(receiveSkillId, receiveSkillName),
        );
    return null;
  } on Failure catch (e) {
    if (e is NetworkFailure) {
      return _queueOffline(
        uid: uid,
        receiverUid: receiverUid,
        teachSkillId: teachSkillId,
        teachSkillName: teachSkillName,
        receiveSkillId: receiveSkillId,
        receiveSkillName: receiveSkillName,
      );
    }
    return e.message;
  } catch (e) {
    if (isOfflineError(e)) {
      return _queueOffline(
        uid: uid,
        receiverUid: receiverUid,
        teachSkillId: teachSkillId,
        teachSkillName: teachSkillName,
        receiveSkillId: receiveSkillId,
        receiveSkillName: receiveSkillName,
      );
    }
    return '$e';
  }
}

/// The request is stored locally and replayed by `OfflineSyncHost` as soon as
/// the device is back online (a Firestore transaction cannot be queued by the
/// SDK itself, so it fails outright while offline).
Future<String?> _queueOffline({
  required String uid,
  required String receiverUid,
  required String teachSkillId,
  required String teachSkillName,
  required String receiveSkillId,
  required String receiveSkillName,
}) async {
  await OfflineQueue.add('exchange_request', {
    'uid': uid,
    'receiverUid': receiverUid,
    'teachSkillId': teachSkillId,
    'teachSkillName': teachSkillName,
    'receiveSkillId': receiveSkillId,
    'receiveSkillName': receiveSkillName,
  });
  return kRequestQueuedMessage;
}

/// Returned (as the "error" text) when a request was queued instead of sent.
const kRequestQueuedMessage =
    'You are offline — request saved and it will send automatically.';

UserSkill _synthetic(String skillId, String nameUpper) => UserSkill(
      uid: '',
      skillId: skillId,
      skillNameUpper: nameUpper,
      kind: SkillKind.offered,
    );
