import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/models/report.dart';
import '../../domain/models/user_profile.dart';
import '../cloudinary/cloudinary_client.dart';
import '../firebase/firebase_bootstrap.dart';

abstract class UserRepository {
  Stream<UserProfile?> watchUser(String uid);
  Future<UserProfile?> getUser(String uid);
  Future<UserProfile?> getUserByUsername(String username);
  Future<List<UserProfile>> topUsers({int limit = 10});

  Future<void> updateProfile(
    String uid, {
    String? name,
    String? bio,
    String? location,
    AvailabilityStatus? availabilityStatus,
    bool? showEmailOnProfile,
    List<int>? preferredDays,
    List<String>? preferredTimes,
    Map<String, String>? languages,
    Map<String, String>? socialLinks,
  });

  Future<String> uploadAvatar(String uid, Uint8List bytes, String fileName);
  Future<void> touchLastSeen(String uid);
  Future<void> setFcmToken(String uid, String token);
  Future<void> removeFcmToken(String uid, String token);

  /// Bookmarked profiles ("saved people"). [watchSavedUids] drives both the
  /// bookmark state on profiles and the saved-people list.
  Stream<Set<String>> watchSavedUids(String myUid);
  Future<void> setSaved(String myUid, String targetUid, bool save);

  Stream<Set<String>> watchBlockedUids(String myUid);
  Future<void> blockUser(String myUid, String otherUid, String otherName);
  Future<void> unblockUser(String myUid, String otherUid);
  Future<Set<String>> blockedUids(String myUid);
  Future<Set<String>> blockedByUids(String myUid);
  Future<bool> isBlockedEitherDirection(String a, String b);
}

class FirebaseUserRepository implements UserRepository {
  FirebaseUserRepository(this._bootstrap, this._cloudinary);

  final FirebaseBootstrap _bootstrap;
  final CloudinaryClient _cloudinary;

  FirebaseFirestore get _db => _bootstrap.firestore;

  UserProfile? _map(DocumentSnapshot<Map<String, dynamic>> doc) =>
      doc.exists ? UserProfile.fromFirestore(doc.id, doc.data()!) : null;

  @override
  Stream<UserProfile?> watchUser(String uid) {
    if (uid.isEmpty) return Stream.value(null);
    return _db
        .collection('users')
        .doc(uid)
        .snapshots()
        .map(_map)
        .handleError((_) => null);
  }

  @override
  Future<UserProfile?> getUser(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final doc = await _db.collection('users').doc(uid).get();
      return _map(doc);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<UserProfile?> getUserByUsername(String username) async {
    final claim =
        await _db.collection('usernames').doc(username.toLowerCase()).get();
    if (!claim.exists) return null;
    final uid = (claim.data()!['uid'] as String?) ?? '';
    if (uid.isEmpty) return null;
    return getUser(uid);
  }

  @override
  Future<List<UserProfile>> topUsers({int limit = 10}) async {
    final snap = await _db
        .collection('users')
        .where('isBlocked', isEqualTo: false)
        .where('role', isEqualTo: 'user')
        .orderBy('completedExchanges', descending: true)
        .limit(50)
        .get();
    final seen = <String>{};
    return snap.docs
        .map((d) => UserProfile.fromFirestore(d.id, d.data()))
        .where((u) => u.uid.isNotEmpty && seen.add(u.uid))
        .toList();
  }

  @override
  Future<void> updateProfile(
    String uid, {
    String? name,
    String? bio,
    String? location,
    AvailabilityStatus? availabilityStatus,
    bool? showEmailOnProfile,
    List<int>? preferredDays,
    List<String>? preferredTimes,
    Map<String, String>? languages,
    Map<String, String>? socialLinks,
  }) async {
    final data = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) data['name'] = name.trim();
    if (bio != null) data['bio'] = bio.trim();
    if (location != null) data['location'] = location.trim();
    if (availabilityStatus != null) {
      data['availabilityStatus'] = availabilityStatus.label;
      data['availability'] = availabilityStatus.isAvailable;
    }
    if (showEmailOnProfile != null) {
      data['showEmailOnProfile'] = showEmailOnProfile;
    }
    if (preferredDays != null) data['preferredDays'] = preferredDays;
    if (preferredTimes != null) data['preferredTimes'] = preferredTimes;
    if (languages != null) data['languages'] = languages;
    if (socialLinks != null) data['socialLinks'] = socialLinks;
    if (data.isEmpty) return;
    await _db.collection('users').doc(uid).update(data);
  }

  @override
  Future<String> uploadAvatar(String uid, Uint8List bytes, String fileName) async {
    // Uploads go to Cloudinary (unsigned preset — no secrets in the app);
    // only the resulting public URL is stored in Firestore.
    final result = await _cloudinary.uploadAvatar(
      bytes: bytes,
      fileName: fileName,
      uid: uid,
    );
    await _db.collection('users').doc(uid).update({'photoUrl': result.url});
    try {
      await _bootstrap.auth.currentUser?.updatePhotoURL(result.url);
    } catch (_) {}
    return result.url;
  }

  @override
  Future<void> touchLastSeen(String uid) async {
    await _db
        .collection('users')
        .doc(uid)
        .update({'lastSeenAt': FieldValue.serverTimestamp()});
  }

  @override
  Future<void> setFcmToken(String uid, String token) async {
    await _db.collection('users').doc(uid).update({
      'fcmTokens.$token': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> removeFcmToken(String uid, String token) async {
    await _db.collection('users').doc(uid).update({
      'fcmTokens.$token': FieldValue.delete(),
    });
  }

  @override
  Future<void> blockUser(String myUid, String otherUid, String otherName) async {
    if (myUid == otherUid) {
      throw const ValidationFailure('You cannot block yourself.');
    }
    final other = await getUser(otherUid);
    if (other == null) throw const NotFoundFailure('User not found.');
    if (other.isAdmin) {
      throw const ValidationFailure('Administrator accounts cannot be blocked.');
    }

    final docId = BlockedUser.documentIdFor(myUid, otherUid);
    final blockRef = _db.collection('blocks').doc(docId);

    await _db.runTransaction((tx) async {
      final blockSnap = await tx.get(blockRef);
      if (!blockSnap.exists) {
        tx.set(blockRef, {
          'blockerUid': myUid,
          'blockedUid': otherUid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      // Web parity: blocking force-rejects all active requests between the
      // pair and resets the completion handshake flags.
      final activeStatuses = RequestStatus.values
          .where((s) => s.blocksNewRequest)
          .map((s) => s.value)
          .toList();
      final sent = await _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: myUid)
          .where('receiverUid', isEqualTo: otherUid)
          .where('status', whereIn: activeStatuses)
          .get();
      final received = await _db
          .collection('exchangeRequests')
          .where('senderUid', isEqualTo: otherUid)
          .where('receiverUid', isEqualTo: myUid)
          .where('status', whereIn: activeStatuses)
          .get();
      for (final d in [...sent.docs, ...received.docs]) {
        tx.update(d.reference, {
          'status': RequestStatus.rejected.value,
          'isCompletedBySender': false,
          'isCompletedByReceiver': false,
          'senderConfirmed': false,
          'receiverConfirmed': false,
          'updatedAt': FieldValue.serverTimestamp(),
          'lastActivityAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  @override
  Future<void> unblockUser(String myUid, String otherUid) async {
    await _db
        .collection('blocks')
        .doc(BlockedUser.documentIdFor(myUid, otherUid))
        .delete();
  }

  @override
  Stream<Set<String>> watchBlockedUids(String myUid) {
    return _db
        .collection('blocks')
        .where('blockerUid', isEqualTo: myUid)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => (d.data()['blockedUid'] as String?) ?? '')
            .where((u) => u.isNotEmpty)
            .toSet());
  }

  @override
  Future<Set<String>> blockedUids(String myUid) async {
    final snap = await _db
        .collection('blocks')
        .where('blockerUid', isEqualTo: myUid)
        .get();
    return snap.docs
        .map((d) => (d.data()['blockedUid'] as String?) ?? '')
        .where((u) => u.isNotEmpty)
        .toSet();
  }

  @override
  Future<Set<String>> blockedByUids(String myUid) async {
    final snap = await _db
        .collection('blocks')
        .where('blockedUid', isEqualTo: myUid)
        .get();
    return snap.docs
        .map((d) => (d.data()['blockerUid'] as String?) ?? '')
        .where((u) => u.isNotEmpty)
        .toSet();
  }

  @override
  Future<bool> isBlockedEitherDirection(String a, String b) async {
    final snap1 = await _db
        .collection('blocks')
        .doc(BlockedUser.documentIdFor(a, b))
        .get();
    if (snap1.exists) return true;
    final snap2 = await _db
        .collection('blocks')
        .doc(BlockedUser.documentIdFor(b, a))
        .get();
    return snap2.exists;
  }

  @override
  Stream<Set<String>> watchSavedUids(String myUid) {
    return _db
        .collection('savedProfiles')
        .where('ownerUid', isEqualTo: myUid)
        .limit(200)
        .snapshots()
        .map((snap) => {
              for (final d in snap.docs)
                (d.data()['targetUid'] as String?) ?? ''
            }..remove(''));
  }

  @override
  Future<void> setSaved(String myUid, String targetUid, bool save) async {
    final ref =
        _db.collection('savedProfiles').doc('${myUid}_$targetUid');
    if (save) {
      await ref.set({
        'ownerUid': myUid,
        'targetUid': targetUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await ref.delete();
    }
  }
}

/// Deterministic, unique-per-skill-name document id
/// (`userSkills`/`skills` collections) — base64url of the uppercase name.
// ignore: library_private_types_in_public_api
String skillDocumentId(String nameUpper) =>
    base64UrlEncode(utf8.encode(nameUpper)).split('=').first;
