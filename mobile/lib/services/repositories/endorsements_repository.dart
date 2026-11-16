import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/endorsement.dart';
import '../firebase/firebase_bootstrap.dart';

abstract class EndorsementsRepository {
  /// Every endorsement received by [uid] (public — shown on profiles).
  Stream<List<Endorsement>> watchForUser(String uid);

  /// Whether [myUid] already endorsed [toUid] for [skillId].
  Future<bool> hasEndorsed(String myUid, String toUid, String skillId);

  /// Whether [a] and [b] share a completed exchange (endorsement eligibility).
  Future<bool> hasCompletedExchange(String a, String b);

  /// The id of a completed exchange between the two users (rules need it to
  /// verify endorsement eligibility), or null.
  Future<String?> findCompletedRequestId(String a, String b);

  Future<void> endorse({
    required String fromUid,
    required String fromName,
    required String toUid,
    required String skillId,
    required String skillNameUpper,
    required String exchangeRequestId,
  });

  Future<void> withdraw(String fromUid, String toUid, String skillId);
}

class FirebaseEndorsementsRepository implements EndorsementsRepository {
  FirebaseEndorsementsRepository(this._bootstrap);

  final FirebaseBootstrap _bootstrap;

  FirebaseFirestore get _db => _bootstrap.firestore;

  @override
  Stream<List<Endorsement>> watchForUser(String uid) {
    return _db
        .collection('endorsements')
        .where('toUid', isEqualTo: uid)
        .limit(300)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Endorsement.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<bool> hasEndorsed(String myUid, String toUid, String skillId) async {
    final doc =
        await _db.collection('endorsements').doc('${toUid}_${skillId}_$myUid').get();
    return doc.exists;
  }

  @override
  Future<bool> hasCompletedExchange(String a, String b) async {
    final results = await Future.wait([
      _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: a)
          .where('receiverUid', isEqualTo: b)
          .where('status', isEqualTo: 'completed')
          .limit(1)
          .get(),
      _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: b)
          .where('receiverUid', isEqualTo: a)
          .where('status', isEqualTo: 'completed')
          .limit(1)
          .get(),
    ]);
    return results.any((snap) => snap.docs.isNotEmpty);
  }

  @override
  Future<String?> findCompletedRequestId(String a, String b) async {
    final results = await Future.wait([
      _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: a)
          .where('receiverUid', isEqualTo: b)
          .where('status', isEqualTo: 'completed')
          .limit(1)
          .get(),
      _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: b)
          .where('receiverUid', isEqualTo: a)
          .where('status', isEqualTo: 'completed')
          .limit(1)
          .get(),
    ]);
    for (final snap in results) {
      if (snap.docs.isNotEmpty) return snap.docs.first.id;
    }
    return null;
  }

  @override
  Future<void> endorse({
    required String fromUid,
    required String fromName,
    required String toUid,
    required String skillId,
    required String skillNameUpper,
    required String exchangeRequestId,
  }) async {
    final endorsement = Endorsement(
      fromUid: fromUid,
      fromName: fromName,
      toUid: toUid,
      skillId: skillId,
      skillNameUpper: skillNameUpper,
      exchangeRequestId: exchangeRequestId,
    );
    // The deterministic id makes double-endorsements a harmless overwrite;
    // the security rules independently verify the completed exchange.
    await _db
        .collection('endorsements')
        .doc(endorsement.documentId)
        .set(endorsement.toFirestore());
  }

  @override
  Future<void> withdraw(String fromUid, String toUid, String skillId) async {
    await _db
        .collection('endorsements')
        .doc('${toUid}_${skillId}_$fromUid')
        .delete();
  }
}
