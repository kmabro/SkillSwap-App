import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/logic/request_lifecycle.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/exchange_request.dart';
import '../../domain/models/learning_plan.dart';
import '../../domain/models/skill.dart';
import '../../domain/models/user_profile.dart';
import '../firebase/firebase_bootstrap.dart';
import '../push/push_relay.dart';

abstract class RequestsRepository {
  Stream<List<ExchangeRequest>> watchIncoming(String uid);
  Stream<List<ExchangeRequest>> watchOutgoing(String uid);
  Stream<List<ExchangeRequest>> watchActive(String uid);
  Stream<List<ExchangeRequest>> watchCompleted(String uid);
  Future<ExchangeRequest?> getRequest(String requestId);

  Future<ExchangeRequest> sendRequest({
    required String myUid,
    required UserProfile receiver,
    required UserSkill offeredSkill, // must be in my offered list
    required UserSkill requestedSkill, // must be in their offered list
  });

  Future<ExchangeRequest> performAction(
    String requestId,
    String actorUid, {
    required RequestAction action,
    String? counterSkillId,
    String? counterSkillName,
  });

  Future<ExchangeRequest> scheduleSession(
    String requestId,
    String actorUid, {
    required bool accept,
    DateTime? proposedAt,
  });

  Future<ExchangeRequest> openSession(String requestId, String actorUid);
  Future<void> sessionHeartbeat(String requestId, String actorUid);
  Future<void> leaveSession(String requestId, String actorUid);
  Future<ExchangeRequest> completeSession(String requestId, String actorUid);

  /// Web parity: terminate accepted/awaiting requests inactive for 30 days.
  Future<void> autoTerminateStale(String uid, {bool enabled = true});

  /// Persist an AI-generated learning plan on the exchange document.
  Future<void> saveLearningPlan(String requestId, LearningPlan plan);

  /// Persist an AI-generated completion recap.
  Future<void> saveSessionRecap(String requestId, String recap);

  /// Shared learning log (both partners read/write).
  Stream<List<ExchangeNote>> watchNotes(String requestId);
  Future<void> addNote(String requestId, String authorUid, String authorName,
      String text);
}

class FirebaseRequestsRepository implements RequestsRepository {
  FirebaseRequestsRepository(this._bootstrap);

  final FirebaseBootstrap _bootstrap;
  static const _uuid = Uuid();

  /// Notification bodies are capped at 255 chars by the security rules; a
  /// long display name plus two 80-char skill names can exceed that and would
  /// otherwise take the whole transaction down with permission-denied.
  static String _clip(String message) =>
      message.length <= 255 ? message : '${message.substring(0, 252)}…';

  FirebaseFirestore get _db => _bootstrap.firestore;

  static const _activeStatuses = ['pending', 'countered', 'accepted',
      'awaiting_confirmation'];

  List<ExchangeRequest> _mapList(QuerySnapshot<Map<String, dynamic>> snap) {
    return snap.docs
        .map((d) => ExchangeRequest.fromFirestore(d.id, d.data()))
        .toList();
  }

  @override
  Stream<List<ExchangeRequest>> watchIncoming(String uid) {
    // Single equality query avoids requiring a composite Firestore index.
    // Partitioning and sorting are cleanly finalized in-memory.
    final incomingToMe = _db
        .collection('exchangeRequests')
        .where('receiverUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.pending)
            .toList());
    final counteredToMe = _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.countered)
            .toList());
    return _mergeLatestSorted(incomingToMe, counteredToMe);
  }

  @override
  Stream<List<ExchangeRequest>> watchOutgoing(String uid) {
    // Single equality query avoids requiring a composite Firestore index.
    final myPending = _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.pending)
            .toList());
    final myCounters = _db
        .collection('exchangeRequests')
        .where('receiverUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.countered)
            .toList());
    return _mergeLatestSorted(myPending, myCounters);
  }

  @override
  Stream<List<ExchangeRequest>> watchActive(String uid) {
    // Ongoing/Active exchanges: accepted or awaiting completion confirmation
    final asSender = _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) =>
                r.status == RequestStatus.accepted ||
                r.status == RequestStatus.awaitingConfirmation)
            .toList());
    final asReceiver = _db
        .collection('exchangeRequests')
        .where('receiverUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) =>
                r.status == RequestStatus.accepted ||
                r.status == RequestStatus.awaitingConfirmation)
            .toList());
    return _mergeLatestSorted(asSender, asReceiver);
  }

  @override
  Stream<List<ExchangeRequest>> watchCompleted(String uid) {
    final asSender = _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.completed)
            .toList());
    final asReceiver = _db
        .collection('exchangeRequests')
        .where('receiverUid', isEqualTo: uid)
        .snapshots()
        .map((snap) => _mapList(snap)
            .where((r) => r.status == RequestStatus.completed)
            .toList());
    return _mergeLatestSorted(asSender, asReceiver);
  }

  /// Merge two request streams: union of the latest snapshots from each,
  /// deduped by id, sorted by updatedAt desc.
  static Stream<List<ExchangeRequest>> _mergeLatestSorted(
    Stream<List<ExchangeRequest>> a,
    Stream<List<ExchangeRequest>> b,
  ) {
    return Stream.multi((controller) {
      List<ExchangeRequest>? listA;
      List<ExchangeRequest>? listB;
      var doneA = false;
      var doneB = false;
      void maybeClose() {
        if (doneA && doneB) controller.close();
      }

      void emit() {
        if (listA == null || listB == null) return; // wait for both streams
        final map = <String, ExchangeRequest>{};
        for (final r in [...listA!, ...listB!]) {
          map[r.id] = r;
        }
        final list = map.values.toList()
          ..sort((x, y) => (y.updatedAt ?? DateTime(1970))
              .compareTo(x.updatedAt ?? DateTime(1970)));
        controller.add(list);
      }

      final sa = a.listen((list) {
        listA = list;
        emit();
      }, onDone: () {
        doneA = true;
        maybeClose();
      }, onError: controller.addError);
      final sb = b.listen((list) {
        listB = list;
        emit();
      }, onDone: () {
        doneB = true;
        maybeClose();
      }, onError: controller.addError);
      controller.onCancel = () {
        sa.cancel();
        sb.cancel();
      };
    });
  }

  @override
  Future<ExchangeRequest?> getRequest(String requestId) async {
    final doc = await _db.collection('exchangeRequests').doc(requestId).get();
    if (!doc.exists) return null;
    return ExchangeRequest.fromFirestore(doc.id, doc.data()!);
  }

  @override
  Future<ExchangeRequest> sendRequest({
    required String myUid,
    required UserProfile receiver,
    required UserSkill offeredSkill, // must be in my offered list
    required UserSkill requestedSkill, // must be in their offered list
  }) async {
    final meDoc = await _db.collection('users').doc(myUid).get();
    final myName = (meDoc.data()?['name'] as String?) ?? '';
    final requestId = _uuid.v4();

    // Skill membership is re-verified from real documents — the caller's
    // skill arguments are ids only (web parity: offered must be mine,
    // requested must be theirs).
    final mine = await _db
        .collection('userSkills')
        .doc('${myUid}_${offeredSkill.skillId}_offered')
        .get();
    if (!mine.exists) {
      throw const ValidationFailure(
          'That skill is not in your offered list.');
    }
    final theirs = await _db
        .collection('userSkills')
        .doc('${receiver.uid}_${requestedSkill.skillId}_offered')
        .get();
    if (!theirs.exists) {
      throw const ValidationFailure(
          'That user no longer offers the requested skill.');
    }
    final offeredName =
        (mine.data()!['skillNameUpper'] as String?) ?? offeredSkill.skillNameUpper;
    final requestedName = (theirs.data()!['skillNameUpper'] as String?) ??
        requestedSkill.skillNameUpper;

    // Block checks (either direction).
    final b1 = await _db
        .collection('blocks')
        .doc('${myUid}_${receiver.uid}')
        .get();
    final b2 = await _db
        .collection('blocks')
        .doc('${receiver.uid}_$myUid')
        .get();
    final blocked = b1.exists || b2.exists;

    // Active / duplicate-pending guards.
    final sentActive = await _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: myUid)
        .where('receiverUid', isEqualTo: receiver.uid)
        .where('status', whereIn: _activeStatuses)
        .get();
    final receivedActive = await _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: receiver.uid)
        .where('receiverUid', isEqualTo: myUid)
        .where('status', whereIn: _activeStatuses)
        .get();
    final activeBetweenPair = sentActive.docs.isNotEmpty ||
        receivedActive.docs.isNotEmpty;
    final duplicatePending = sentActive.docs.any((d) =>
        d.data()['status'] == 'pending' &&
        d.data()['offeredSkillId'] == offeredSkill.skillId &&
        d.data()['requestedSkillId'] == requestedSkill.skillId);

    final request = RequestLifecycle.buildNewRequest(
      senderUid: myUid,
      senderName: myName,
      receiver: UserProfileLite(
          uid: receiver.uid, name: receiver.name, isBlocked: receiver.isBlocked),
      offeredSkillId: offeredSkill.skillId,
      offeredSkillName: offeredName,
      requestedSkillId: requestedSkill.skillId,
      requestedSkillName: requestedName,
      blockedEitherDirection: blocked,
      activeRequestExistsBetweenPair: activeBetweenPair,
      duplicatePendingExists: duplicatePending,
      requestId: requestId,
    );

    final ref = _db.collection('exchangeRequests').doc(requestId);
    await _db.runTransaction((tx) async {
      tx.set(ref, {
        ...request.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'lastActivityAt': FieldValue.serverTimestamp(),
      });
      // Trust-metric counters + notification to the receiver.
      tx.update(_db.collection('users').doc(receiver.uid),
          {'receivedRequestCount': FieldValue.increment(1)});
      tx.set(_db.collection('notifications').doc(), {
        'uid': receiver.uid,
        'message': _clip(
            '$myName wants to exchange $offeredName for $requestedName.'),
        'notifType': 'request',
        'route': '/requests',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    return request;
  }

  @override
  Future<ExchangeRequest> performAction(
    String requestId,
    String actorUid, {
    required RequestAction action,
    String? counterSkillId,
    String? counterSkillName,
  }) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);

    var pendingPushes = const <LifecycleNotification>[];
    final result = await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Request not found.');
      var current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);

      // Block guard (web: no action allowed between blocked pairs).
      final b1 = await _db
          .collection('blocks')
          .doc('${current.senderUid}_${current.receiverUid}')
          .get();
      final b2 = await _db
          .collection('blocks')
          .doc('${current.receiverUid}_${current.senderUid}')
          .get();
      if (b1.exists || b2.exists) {
        throw const PermissionFailure(
            'You cannot exchange with this user due to a block.');
      }

      final outcome = RequestLifecycle.apply(
        current,
        action,
        actorUid,
        counterSkillId: counterSkillId,
        counterSkillName: counterSkillName,
      );
      var updated = outcome.updated;

      // One session per exchange: once the swap is completed (or the
      // exchange is terminated) the meeting link is deactivated — the room
      // fields are cleared so the app can never open that room again.
      if (updated.status == RequestStatus.completed ||
          updated.status == RequestStatus.terminated) {
        updated = updated.copyWith(sessionRoom: '', sessionLink: '');
      }

      // On acceptance: ensure the Jitsi session room/link and the
      // conversation doc (web: session record + chat seeding).
      if (updated.status == RequestStatus.accepted) {
        final link = RequestLifecycle.ensureSessionLink(updated.id);
        updated = updated.copyWith(
          sessionRoom: link.room,
          sessionLink: link.link,
          sessionStartedAt: _epochCleared,
        );
        final convId =
            Conversation.conversationIdFor(updated.senderUid, updated.receiverUid);
        tx.set(
          _db.collection('conversations').doc(convId),
          {
            'participants': [updated.senderUid, updated.receiverUid]..sort(),
            'lastMessagePreview': 'Exchange accepted — say hello!',
            'lastMessageSenderUid': '',
            'lastMessageAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        // Accepted-request counter for trust metrics (receiver accepted).
        tx.update(_db.collection('users').doc(updated.receiverUid),
            {'acceptedRequestCount': FieldValue.increment(1)});
      }

      final data = updated.toFirestore();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastActivityAt'] = FieldValue.serverTimestamp();
      tx.update(ref, data);

      // Completion notice: both partners see that the meeting link is dead.
      if (updated.status == RequestStatus.completed) {
        final convId = Conversation.conversationIdFor(
            updated.senderUid, updated.receiverUid);
        tx.set(
          _db.collection('conversations').doc(convId).collection('messages').doc(),
          {
            'senderUid': updated.senderUid,
            'receiverUid': updated.receiverUid,
            'text': '[SYSTEM] Exchange completed — the session meeting link '
                'is now closed.',
            'messageType': 'system',
            'attachmentUrl': '',
            'attachmentType': '',
            'createdAt': FieldValue.serverTimestamp(),
          },
        );
      }

      pendingPushes = outcome.notifications;
      for (final n in outcome.notifications) {
        tx.set(_db.collection('notifications').doc(), {
          'uid': n.recipientUid,
          'message': _clip(n.message),
          'notifType': n.type.value,
          'route': n.route,
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      return updated;
    });
    for (final n in pendingPushes) {
      PushRelay.send(toUid: n.recipientUid, body: n.message, route: n.route);
    }
    return result;
  }

  @override
  Future<ExchangeRequest> scheduleSession(
    String requestId,
    String actorUid, {
    required bool accept,
    DateTime? proposedAt,
  }) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Request not found.');
      final current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
      final updated = accept
          ? RequestLifecycle.acceptSchedule(current, actorUid)
          : RequestLifecycle.scheduleProposal(current, actorUid, proposedAt!);
      final data = updated.toFirestore();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastActivityAt'] = FieldValue.serverTimestamp();
      tx.update(ref, data);
      return updated;
    });
  }

  @override
  Future<ExchangeRequest> openSession(String requestId, String actorUid) async {
    // Web parity: ALLOW_SESSION_CREATION=false disables starting sessions.
    final setting = await _db
        .collection('platformSettings')
        .doc('ALLOW_SESSION_CREATION')
        .get();
    if (setting.exists && setting.data()?['enabled'] == false) {
      throw const UnavailableFailure(
          'Starting sessions is currently disabled by the platform.');
    }
    final ref = _db.collection('exchangeRequests').doc(requestId);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Request not found.');
      final current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
      if (!current.status.isAcceptedLike || !current.involves(actorUid)) {
        throw const PermissionFailure(
            'The session is not available for this exchange.');
      }
      if (current.sessionCompletedAt != null) {
        throw const PermissionFailure('This session has already ended.');
      }
      final link = RequestLifecycle.ensureSessionLink(requestId);
      final firstOpen = current.sessionStartedAt == null;
      final updated = current.copyWith(
        sessionRoom: link.room,
        sessionLink: link.link,
        sessionStartedAt: current.sessionStartedAt ?? DateTime.now(),
        senderLastPingAt: actorUid == current.senderUid
            ? DateTime.now()
            : current.senderLastPingAt,
        receiverLastPingAt: actorUid == current.receiverUid
            ? DateTime.now()
            : current.receiverLastPingAt,
        updatedAt: DateTime.now(),
      );
      final data = updated.toFirestore();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastActivityAt'] = FieldValue.serverTimestamp();
      tx.update(ref, data);

      // Web parity: a system message is posted when the session activates.
      if (firstOpen) {
        final convId = Conversation.conversationIdFor(
            current.senderUid, current.receiverUid);
        tx.set(_db.collection('conversations').doc(convId).collection('messages').doc(), {
          'senderUid': current.senderUid,
          'receiverUid': current.receiverUid,
          'text':
              '[SYSTEM] Video session is now active. Tap "Join Call" in your exchange screen to enter.',
          'messageType': 'system',
          'attachmentUrl': '',
          'attachmentType': '',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      // Notify the partner that this user has joined / opened the session
      final otherUid = actorUid == current.senderUid
          ? current.receiverUid
          : current.senderUid;
      final actorName = actorUid == current.senderUid
          ? current.senderName
          : current.receiverName;

      tx.set(_db.collection('notifications').doc(), {
        'uid': otherUid,
        'message': '$actorName has joined the video session! Tap to enter.',
        'notifType': 'request',
        'route': '/session/$requestId',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      return updated;
    });
  }

  @override
  Future<void> sessionHeartbeat(String requestId, String actorUid) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);
    final snap = await ref.get();
    if (!snap.exists) throw const NotFoundFailure('Request not found.');
    final current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
    if (!current.involves(actorUid) ||
        !current.status.isAcceptedLike ||
        current.sessionCompletedAt != null) {
      throw const PermissionFailure('Session is not active.');
    }
    await ref.update({
      actorUid == current.senderUid
          ? 'senderLastPingAt'
          : 'receiverLastPingAt': FieldValue.serverTimestamp(),
      'lastActivityAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> leaveSession(String requestId, String actorUid) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);
    final snap = await ref.get();
    if (!snap.exists) return;
    final current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
    await ref.update({
      actorUid == current.senderUid
          ? 'senderLastPingAt'
          : 'receiverLastPingAt': _epochCleared,
    });
  }

  @override
  Future<ExchangeRequest> completeSession(
      String requestId, String actorUid) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);
    var pendingPushes = const <LifecycleNotification>[];
    final result = await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Request not found.');
      final current = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
      if (!current.involves(actorUid)) {
        throw const PermissionFailure(
            'You are not a participant in this exchange.');
      }
      final outcome = RequestLifecycle.completeSession(current, DateTime.now());
      pendingPushes = outcome.notifications;
      final data = outcome.updated.toFirestore();
      // Deactivate the meeting link the moment the exchange completes.
      if (outcome.updated.status == RequestStatus.completed) {
        data['sessionRoom'] = '';
        data['sessionLink'] = '';
      }
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastActivityAt'] = FieldValue.serverTimestamp();
      tx.update(ref, data);

      final convId = Conversation.conversationIdFor(
          current.senderUid, current.receiverUid);
      tx.set(_db.collection('conversations').doc(convId).collection('messages').doc(), {
        'senderUid': current.senderUid,
        'receiverUid': current.receiverUid,
        'text': '[SYSTEM] Session marked as completed.',
        'messageType': 'system',
        'attachmentUrl': '',
        'attachmentType': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
      for (final n in outcome.notifications) {
        tx.set(_db.collection('notifications').doc(), {
          'uid': n.recipientUid,
          'message': _clip(n.message),
          'notifType': n.type.value,
          'route': n.route,
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      // Completed-exchange counters feed homepage top users.
      tx.update(_db.collection('users').doc(current.senderUid),
          {'completedExchanges': FieldValue.increment(1)});
      tx.update(_db.collection('users').doc(current.receiverUid),
          {'completedExchanges': FieldValue.increment(1)});
      return outcome.updated;
    });
    for (final n in pendingPushes) {
      PushRelay.send(toUid: n.recipientUid, body: n.message, route: n.route);
    }
    return result;
  }

  @override
  Future<void> autoTerminateStale(String uid, {bool enabled = true}) async {
    if (!enabled) return;
    final now = DateTime.now();
    final mine = await _db
        .collection('exchangeRequests')
        .where('senderUid', isEqualTo: uid)
        .where('status', whereIn: ['accepted', 'awaiting_confirmation'])
        .get();
    final theirs = await _db
        .collection('exchangeRequests')
        .where('receiverUid', isEqualTo: uid)
        .where('status', whereIn: ['accepted', 'awaiting_confirmation'])
        .get();

    final batch = _db.batch();
    var writes = 0;
    for (final d in [...mine.docs, ...theirs.docs]) {
      final r = ExchangeRequest.fromFirestore(d.id, d.data());
      final terminated = RequestLifecycle.autoTerminateIfStale(r, now);
      if (terminated == null) continue;
      final data = terminated.toFirestore();
      data['updatedAt'] = FieldValue.serverTimestamp();
      batch.update(d.reference, data);
      writes++;
      final convId =
          Conversation.conversationIdFor(r.senderUid, r.receiverUid);
      batch.set(
          _db.collection('conversations').doc(convId).collection('messages').doc(),
          {
            'senderUid': r.senderUid,
            'receiverUid': r.receiverUid,
            'text': '[SYSTEM] Session automatically terminated after 1 month '
                'of inactivity.',
            'messageType': 'system',
            'attachmentUrl': '',
            'attachmentType': '',
            'createdAt': FieldValue.serverTimestamp(),
          });
      if (++writes > 400) break; // batch limit safety
    }
    if (writes > 0) await batch.commit();
  }

  static final DateTime _epochCleared = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<void> saveLearningPlan(String requestId, LearningPlan plan) async {
    await _db.collection('exchangeRequests').doc(requestId).update({
      'learningPlan': plan.toFirestore(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> saveSessionRecap(String requestId, String recap) async {
    await _db.collection('exchangeRequests').doc(requestId).update({
      'sessionRecap': recap,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<ExchangeNote>> watchNotes(String requestId) {
    return _db
        .collection('exchangeRequests')
        .doc(requestId)
        .collection('notes')
        .orderBy('createdAt', descending: false)
        .limit(200)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ExchangeNote.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> addNote(String requestId, String authorUid, String authorName,
      String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.length > 2000) {
      throw const ValidationFailure('Notes are limited to 2000 characters.');
    }
    await _db
        .collection('exchangeRequests')
        .doc(requestId)
        .collection('notes')
        .add({
      'authorUid': authorUid,
      'authorName': authorName,
      'text': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
