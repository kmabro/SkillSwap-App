import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/logic/validators.dart';
import '../../domain/models/skill.dart';
import '../firebase/firebase_bootstrap.dart';
import '../push/push_relay.dart';
import 'user_repository.dart';

abstract class SkillsRepository {
  Stream<List<UserSkill>> watchUserSkills(String uid);
  Future<List<UserSkill>> userSkills(String uid);

  /// Adds a skill to the user's offered/wanted list. Creates the catalog
  /// entry on first use; rejects blocked skills, duplicates and list overflow.
  Future<UserSkill> addSkill({
    required String uid,
    required String skillName,
    required SkillKind kind,
    required SkillLevel level,
    required String category,
  });

  Future<void> removeSkill({
    required String uid,
    required String skillId,
    required SkillKind kind,
  });

  /// Catalog browse/search. Firestore supports prefix search natively; the
  /// [query] is used as a case-insensitive prefix on the uppercase name.
  Future<List<Skill>> searchCatalog(String query, {int limit = 50});

  /// Sample of everyone's wanted skills (bounded) — powers the demand radar.
  Future<List<UserSkill>> wantedSkillsSample({int limit = 500});
  Stream<List<Skill>> watchCatalog({int limit = 60});
  Future<void> cleanupOrphanedCatalogSkills();
}

class FirebaseSkillsRepository implements SkillsRepository {
  FirebaseSkillsRepository(this._bootstrap) {
    unawaited(cleanupOrphanedCatalogSkills());
  }

  final FirebaseBootstrap _bootstrap;

  FirebaseFirestore get _db => _bootstrap.firestore;

  @override
  Stream<List<UserSkill>> watchUserSkills(String uid) {
    return _db
        .collection('userSkills')
        .where('uid', isEqualTo: uid)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => UserSkill.fromFirestore(d.id, d.data())).toList());
  }

  @override
  Future<List<UserSkill>> userSkills(String uid) async {
    final snap = await _db
        .collection('userSkills')
        .where('uid', isEqualTo: uid)
        .get();
    return snap.docs.map((d) => UserSkill.fromFirestore(d.id, d.data())).toList();
  }

  @override
  Future<UserSkill> addSkill({
    required String uid,
    required String skillName,
    required SkillKind kind,
    required SkillLevel level,
    required String category,
  }) async {
    final nameError = Validators.skillName(skillName);
    if (nameError != null) throw ValidationFailure(nameError);

    final formattedDisplay = Validators.formatSkillDisplayName(skillName);
    final nameUpper = Validators.normalizeSkillName(skillName);
    final skillId = skillDocumentId(nameUpper);
    final skillRef = _db.collection('skills').doc(skillId);
    final userSkillId = '${uid}_${skillId}_${kind.value}';
    final userSkillRef = _db.collection('userSkills').doc(userSkillId);

    return _db.runTransaction((tx) async {
      final skillSnap = await tx.get(skillRef);
      if (skillSnap.exists && skillSnap.data()?['status'] == 'blocked') {
        throw const ConflictFailure(
            'This skill is currently restricted by the administrator.');
      }

      final existing = await tx.get(userSkillRef);
      if (existing.exists) {
        throw ConflictFailure(
            'This skill is already in your ${kind.value} list.');
      }

      // Max 10 per list (web parity).
      final listSnap = await _db
          .collection('userSkills')
          .where('uid', isEqualTo: uid)
          .where('kind', isEqualTo: kind.value)
          .get();
      if (listSnap.docs.length >= AppConstants.maxSkillsPerList) {
        throw const ConflictFailure(
            'You can keep at most ${AppConstants.maxSkillsPerList} skills '
            'per list. Remove one first.');
      }

      if (!skillSnap.exists) {
        tx.set(skillRef, {
          'nameUpper': nameUpper,
          'nameDisplay': formattedDisplay,
          'category': category.isEmpty ? 'Other' : category,
          'status': 'active',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      final userSkill = UserSkill(
        uid: uid,
        skillId: skillId,
        skillNameUpper: nameUpper,
        skillNameDisplay: formattedDisplay,
        kind: kind,
        level: level,
        category: category.isEmpty ? 'Other' : category,
      );
      tx.set(userSkillRef, userSkill.toFirestore());
      tx.update(_db.collection('users').doc(uid), {
        kind == SkillKind.offered ? 'offeredCount' : 'wantedCount':
            FieldValue.increment(1),
      });
      return userSkill;
    }).then((userSkill) {
      // New-match alerts: everyone whose wanted list contains this skill
      // learns that a teacher just joined. Best-effort and fire-and-forget —
      // a failed alert must never fail the skill save itself.
      if (kind == SkillKind.offered) {
        unawaited(_notifyWanters(uid, userSkill));
      }
      return userSkill;
    });
  }

  Future<void> _notifyWanters(String uid, UserSkill skill) async {
    try {
      final wanters = await _db
          .collection('userSkills')
          .where('skillId', isEqualTo: skill.skillId)
          .where('kind', isEqualTo: 'wanted')
          .limit(50)
          .get();
      final batch = _db.batch();
      for (final d in wanters.docs) {
        final wanterUid = d.data()['uid'] as String? ?? '';
        if (wanterUid.isEmpty || wanterUid == uid) continue;
        batch.set(_db.collection('notifications').doc(), {
          'uid': wanterUid,
          'message': 'A new ${skill.displayLabel} teacher just joined '
              'SkillSwap — check your matches!',
          'notifType': 'new_match',
          'route': '/matches',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
      for (final d in wanters.docs) {
        final wanterUid = d.data()['uid'] as String? ?? '';
        if (wanterUid.isEmpty || wanterUid == uid) continue;
        PushRelay.send(
          toUid: wanterUid,
          body: 'A new ${skill.displayLabel} teacher just joined '
              'SkillSwap — check your matches!',
          route: '/matches',
        );
      }
    } catch (_) {
      // Alerts are optional sugar.
    }
  }

  @override
  Future<void> removeSkill({
    required String uid,
    required String skillId,
    required SkillKind kind,
  }) async {
    final userSkillId = '${uid}_${skillId}_${kind.value}';
    await _db.runTransaction((tx) async {
      final ref = _db.collection('userSkills').doc(userSkillId);
      final snap = await tx.get(ref);
      if (snap.exists) {
        tx.delete(ref);
        tx.update(_db.collection('users').doc(uid), {
          kind == SkillKind.offered ? 'offeredCount' : 'wantedCount':
              FieldValue.increment(-1),
        });
      }
    });

    // Clean up /skills/{skillId} catalog entry if no user offers or wants it anymore
    try {
      final remaining = await _db
          .collection('userSkills')
          .where('skillId', isEqualTo: skillId)
          .limit(1)
          .get();
      if (remaining.docs.isEmpty) {
        await _db.collection('skills').doc(skillId).delete();
      }
    } catch (_) {}
  }

  @override
  Future<void> cleanupOrphanedCatalogSkills() async {
    try {
      final userSkillsSnap = await _db.collection('userSkills').get();
      final activeSkillIds = userSkillsSnap.docs
          .map((d) => d.data()['skillId'] as String? ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();

      final skillsSnap = await _db.collection('skills').get();
      final batch = _db.batch();
      var count = 0;
      for (final doc in skillsSnap.docs) {
        if (!activeSkillIds.contains(doc.id)) {
          batch.delete(doc.reference);
          count++;
          if (count >= 400) {
            await batch.commit();
            count = 0;
          }
        }
      }
      if (count > 0) {
        await batch.commit();
      }
    } catch (_) {}
  }

  @override
  Future<List<UserSkill>> wantedSkillsSample({int limit = 500}) async {
    final snap = await _db
        .collection('userSkills')
        .where('kind', isEqualTo: 'wanted')
        .limit(limit)
        .get();
    return snap.docs
        .map((d) => UserSkill.fromFirestore(d.id, d.data()))
        .toList();
  }

  @override
  Future<List<Skill>> searchCatalog(String query, {int limit = 50}) async {
    final normalized = Validators.normalizeSkillName(query);
    final snap = await _db.collection('userSkills').get();
    final skillMap = <String, Skill>{};
    for (final d in snap.docs) {
      final data = d.data();
      final skillId = data['skillId'] as String? ?? '';
      final nameUpper =
          (data['skillNameUpper'] as String? ?? '').toUpperCase();
      final nameDisplay = data['skillNameDisplay'] as String?;
      final category = data['category'] as String? ?? 'Other';
      if (skillId.isEmpty || nameUpper.isEmpty) continue;

      final matches = normalized.isEmpty ||
          nameUpper.contains(normalized) ||
          (nameDisplay != null &&
              nameDisplay.toLowerCase().contains(query.toLowerCase()));
      if (!matches) continue;

      if (!skillMap.containsKey(skillId) ||
          (skillMap[skillId]!.category == 'Other' && category != 'Other')) {
        skillMap[skillId] = Skill(
          id: skillId,
          nameUpper: nameUpper,
          nameDisplay: nameDisplay,
          category: category,
          status: 'active',
        );
      }
    }
    final list = skillMap.values.toList();
    list.sort((a, b) => a.displayLabel
        .toLowerCase()
        .compareTo(b.displayLabel.toLowerCase()));
    return list.take(limit).toList();
  }

  @override
  Stream<List<Skill>> watchCatalog({int limit = 60}) {
    // Stream distinct skills that currently have at least one active user offering or wanting them.
    return _db.collection('userSkills').snapshots().map((snap) {
      final skillMap = <String, Skill>{};
      for (final d in snap.docs) {
        final data = d.data();
        final skillId = data['skillId'] as String? ?? '';
        final nameUpper =
            (data['skillNameUpper'] as String? ?? '').toUpperCase();
        final nameDisplay = data['skillNameDisplay'] as String?;
        final category = data['category'] as String? ?? 'Other';
        if (skillId.isEmpty || nameUpper.isEmpty) continue;

        if (!skillMap.containsKey(skillId) ||
            (skillMap[skillId]!.category == 'Other' && category != 'Other')) {
          skillMap[skillId] = Skill(
            id: skillId,
            nameUpper: nameUpper,
            nameDisplay: nameDisplay,
            category: category,
            status: 'active',
          );
        }
      }
      final list = skillMap.values.toList();
      list.sort((a, b) => a.displayLabel
          .toLowerCase()
          .compareTo(b.displayLabel.toLowerCase()));
      return list.take(limit).toList();
    });
  }
}
