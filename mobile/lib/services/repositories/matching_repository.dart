import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/enums.dart';
import '../../domain/logic/matching_engine.dart';
import '../../domain/models/skill.dart';
import '../../domain/models/user_profile.dart';
import '../firebase/firebase_bootstrap.dart';

abstract class MatchingRepository {
  /// One-shot match computation (deliberately not a live stream — the web
  /// app also computes matches per page load; a stream would multiply reads).
  Future<List<MatchResult>> computeMatches({
    required String myUid,
    required MatchFilters filters,
  });
}

class FirebaseMatchingRepository implements MatchingRepository {
  FirebaseMatchingRepository(this._bootstrap);

  final FirebaseBootstrap _bootstrap;

  FirebaseFirestore get _db => _bootstrap.firestore;

  static const _chunkSize = 10; // Firestore whereIn limit

  /// Split [values] into Firestore `whereIn`-sized chunks.
  Iterable<List<String>> _chunks(Iterable<String> values) sync* {
    final ids = values.toSet().toList();
    for (var i = 0; i < ids.length; i += _chunkSize) {
      yield ids.sublist(i, (i + _chunkSize).clamp(0, ids.length));
    }
  }

  /// Active-status catalog lookups, batched into `whereIn` chunk queries
  /// (the previous per-skill `doc().get()` loop cost one round-trip per
  /// skill — up to ~20 sequential reads for a full profile).
  Future<Set<String>> _activeSkillIds(Iterable<String> ids) async {
    final chunks = _chunks(ids).toList();
    if (chunks.isEmpty) return const {};
    final snaps = await Future.wait([
      for (final chunk in chunks)
        _db.collection('skills').where(FieldPath.documentId, whereIn: chunk).get(),
    ]);
    return {
      for (final snap in snaps)
        for (final d in snap.docs)
          if (d.data()['status'] == 'active') d.id,
    };
  }

  @override
  Future<List<MatchResult>> computeMatches({
    required String myUid,
    required MatchFilters filters,
  }) async {
    // 1. My skills.
    final mySkillsSnap =
        await _db.collection('userSkills').where('uid', isEqualTo: myUid).get();
    final mySkills = mySkillsSnap.docs
        .map((d) => UserSkill.fromFirestore(d.id, d.data()))
        .toList();
    final myOffered =
        mySkills.where((s) => s.kind == SkillKind.offered).toList();
    final myWanted = mySkills.where((s) => s.kind == SkillKind.wanted).toList();
    if (myOffered.isEmpty && myWanted.isEmpty) return const [];

    final myOfferedIds = myOffered.map((s) => s.skillId).toSet();
    final myWantedIds = myWanted.map((s) => s.skillId).toSet();

    // 2. Everything that only depends on my skill ids — catalog statuses,
    //    complementary skill links, blocks (both directions) and accepted
    //    partners — fires as one parallel wave instead of a query chain.
    //    (Both link lookups always run; _skillLinks returns empty for an
    //    empty id set, keeping wave indices stable.)
    final wave = await Future.wait([
      _activeSkillIds({...myOfferedIds, ...myWantedIds}),
      _skillLinks(myWantedIds, 'offered'),
      _skillLinks(myOfferedIds, 'wanted'),
      _blockPartners(myUid, byField: 'blockerUid', otherField: 'blockedUid'),
      _blockPartners(myUid, byField: 'blockedUid', otherField: 'blockerUid'),
      _acceptedPartners(myUid, asSender: true),
      _acceptedPartners(myUid, asSender: false),
    ]);
    final activeSkillIds = wave[0] as Set<String>;
    bool skillActive(String id) => activeSkillIds.contains(id);

    final candidateUids = <String>{};
    for (final docs in [wave[1], wave[2]]) {
      if (docs is! List<QueryDocumentSnapshot<Map<String, dynamic>>>) continue;
      for (final d in docs) {
        final data = d.data();
        final skillId = data['skillId'] as String? ?? '';
        if (!skillActive(skillId)) continue;
        final uid = data['uid'] as String? ?? '';
        if (uid.isNotEmpty && uid != myUid) candidateUids.add(uid);
      }
    }
    if (candidateUids.isEmpty) return const [];

    // 3. Block exclusion (both directions).
    final blockedByMe = wave[3] as Set<String>;
    final blockingMe = wave[4] as Set<String>;
    final uidsToFetch =
        candidateUids.difference(blockedByMe).difference(blockingMe);
    if (uidsToFetch.isEmpty) return const [];

    final acceptedPartners = {
      ...(wave[5] as Set<String>),
      ...(wave[6] as Set<String>),
    };

    // 4. Candidate profiles + their skill links — one `whereIn` pair of
    //    chunk queries per ten candidates instead of two sequential reads
    //    per candidate.
    final uidChunks = _chunks(uidsToFetch).toList();
    if (uidChunks.isEmpty) return const [];
    final fetches = await Future.wait([
      for (final chunk in uidChunks)
        _db
            .collection('users')
            .where(FieldPath.documentId, whereIn: chunk)
            .get(),
      for (final chunk in uidChunks)
        _db.collection('userSkills').where('uid', whereIn: chunk).get(),
    ]);

    final profiles = <String, DocumentSnapshot<Map<String, dynamic>>>{
      for (final snap in fetches.take(uidChunks.length))
        for (final d in snap.docs) d.id: d,
    };
    final skillsByUid = <String, List<UserSkill>>{};
    for (final snap in fetches.skip(uidChunks.length)) {
      for (final d in snap.docs) {
        final data = d.data();
        final uid = data['uid'] as String? ?? '';
        if (uid.isEmpty) continue;
        (skillsByUid[uid] ??= []).add(UserSkill.fromFirestore(d.id, data));
      }
    }

    final candidates = <MatchCandidate>[];
    for (final entry in profiles.entries) {
      final data = entry.value.data();
      if (data == null) continue;
      if (data['isBlocked'] == true) continue;
      final links = skillsByUid[entry.key] ?? const <UserSkill>[];
      final offered = links
          .where((s) =>
              s.kind == SkillKind.offered &&
              myWantedIds.contains(s.skillId) &&
              skillActive(s.skillId))
          .toList();
      final wanted = links
          .where((s) =>
              s.kind == SkillKind.wanted &&
              myOfferedIds.contains(s.skillId) &&
              skillActive(s.skillId))
          .toList();
      if (offered.isEmpty || wanted.isEmpty) continue;

      candidates.add(MatchCandidate(
        profile: UserProfile.fromFirestore(entry.key, data),
        offered: offered,
        wanted: wanted,
        hasAcceptedRequestWithMe: acceptedPartners.contains(entry.key),
      ));
    }

    return MatchingEngine.computeMatches(
      myUid: myUid,
      myOffered: myOffered,
      myWanted: myWanted,
      candidates: candidates,
      filters: filters,
    );
  }

  /// Complementary skill links for candidate discovery: everyone whose
  /// [wantedKind] link targets one of [skillIds].
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _skillLinks(
    Iterable<String> skillIds,
    String wantedKind,
  ) async {
    final chunks = _chunks(skillIds).toList();
    if (chunks.isEmpty) return const [];
    final snaps = await Future.wait([
      for (final chunk in chunks)
        _db
            .collection('userSkills')
            .where('skillId', whereIn: chunk)
            .where('kind', isEqualTo: wantedKind)
            .get(),
    ]);
    return [for (final s in snaps) ...s.docs];
  }

  /// The set of uids related to me via the `blocks` collection.
  /// [byField] is my field, [otherField] the partner's.
  Future<Set<String>> _blockPartners(
    String myUid, {
    required String byField,
    required String otherField,
  }) async {
    final snap = await _db
        .collection('blocks')
        .where(byField, isEqualTo: myUid)
        .get();
    return {
      for (final d in snap.docs)
        if ((d.data()[otherField] as String?)?.isNotEmpty ?? false)
          d.data()[otherField] as String,
    };
  }

  /// Partners with an accepted exchange with me.
  Future<Set<String>> _acceptedPartners(
    String myUid, {
    required bool asSender,
  }) async {
    final snap = await _db
        .collection('exchangeRequests')
        .where(asSender ? 'senderUid' : 'receiverUid', isEqualTo: myUid)
        .where('status', isEqualTo: 'accepted')
        .get();
    return {
      for (final d in snap.docs)
        (d.data()[asSender ? 'receiverUid' : 'senderUid'] as String?) ?? '',
    }..remove('');
  }
}
