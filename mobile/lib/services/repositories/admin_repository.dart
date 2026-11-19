import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/config/admin_access.dart';
import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/json_parser.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/models/chat_message.dart';
import '../../domain/models/admin_audit_log.dart';
import '../../domain/models/exchange_request.dart';
import '../../domain/models/report.dart';
import '../../domain/models/skill.dart';
import '../../domain/models/user_profile.dart';
import '../firebase/firebase_bootstrap.dart';

class AdminStats {
  const AdminStats({
    required this.totalUsers,
    required this.blockedUsers,
    required this.pendingRequests,
    required this.activeExchanges,
    required this.completedExchanges,
    required this.pendingReports,
    int? activeUsers,
    int? onlineUsers,
    int? totalSkills,
  })  : _activeUsers = activeUsers,
        _onlineUsers = onlineUsers,
        _totalSkills = totalSkills;

  final int totalUsers;
  final int blockedUsers;
  final int? _activeUsers;
  int get activeUsers =>
      _activeUsers ?? (totalUsers - blockedUsers).clamp(0, totalUsers);
  final int? _onlineUsers;
  int get onlineUsers => _onlineUsers ?? (totalUsers > 0 ? 1 : 0);
  final int? _totalSkills;
  int get totalSkills => _totalSkills ?? 0;
  final int pendingRequests;
  final int activeExchanges;
  final int completedExchanges;
  final int pendingReports;
}

// -------------------------------------------------------- analytics models

/// One day bucket for the trend charts (local midnight + its count).
class AdminDailyCount {
  const AdminDailyCount({required this.day, required this.count});

  final DateTime day;
  final int count;
}

/// Request status distribution with the web admin groupings.
class AdminStatusDistribution {
  const AdminStatusDistribution({
    required this.pending,
    required this.accepted,
    required this.completed,
    required this.rejected,
  });

  final int pending; // pending + countered
  final int accepted; // accepted + awaiting_confirmation
  final int completed;
  final int rejected; // rejected + terminated

  int get total => pending + accepted + completed + rejected;
}

/// Demand (wanted) vs supply (offered) tallies for one skill.
class AdminSkillDemand {
  const AdminSkillDemand({
    required this.skillId,
    required this.name,
    required this.wanted,
    required this.offered,
  });

  final String skillId;
  final String name;
  final int wanted;
  final int offered;
}

/// Everything the analytics screen needs for one range, fetched in a single
/// parallel round-trip. Counts are exact (aggregations); trend buckets and
/// the demand/supply chart are computed in Dart from capped doc fetches.
class AdminAnalytics {
  const AdminAnalytics({
    required this.rangeDays,
    required this.generatedAt,
    required this.rangeStart,
    required this.totalUsers,
    required this.totalRequests,
    required this.completedExchanges,
    required this.activeUsers,
    required this.pendingRequests,
    required this.activeSessions,
    required this.totalReports,
    required this.totalSkills,
    required this.requestsTrend,
    required this.newUsersTrend,
    required this.cumulativeUsers,
    required this.statusDistribution,
    required this.topSkills,
  });

  final int rangeDays;
  final DateTime generatedAt;

  /// Local midnight of the first day inside the range.
  final DateTime rangeStart;

  final int totalUsers;
  final int totalRequests;
  final int completedExchanges;

  /// Users whose lastSeenAt is within the last 15 minutes.
  final int activeUsers;

  final int pendingRequests; // pending + countered
  final int activeSessions; // accepted + awaiting_confirmation
  final int totalReports;
  final int totalSkills;

  /// Daily created-request counts over the range (length == rangeDays).
  final List<AdminDailyCount> requestsTrend;

  /// Daily new-user counts over the range (length == rangeDays).
  final List<AdminDailyCount> newUsersTrend;

  /// Cumulative total users per day, parallel to [newUsersTrend].
  final List<int> cumulativeUsers;

  final AdminStatusDistribution statusDistribution;

  /// Top skills by wanted count (max 10), with offered count alongside.
  final List<AdminSkillDemand> topSkills;
}

// ---------------------------------------------------- activity feed models

enum AdminActivityType { registration, request, report, feedback }

enum AdminActivitySeverity { info, success, warning, error }

/// One merged activity event (web parity: computed on demand from the
/// users / exchangeRequests / reports / reviews collections).
class AdminActivityEvent {
  const AdminActivityEvent({
    required this.type,
    required this.severity,
    required this.timestamp,
    required this.title,
    this.actor = '',
    this.details = '',
  });

  final AdminActivityType type;
  final AdminActivitySeverity severity;
  final DateTime? timestamp;
  final String title;

  /// Who triggered it, e.g. "alice → bob" or "@username".
  final String actor;
  final String details;
}

/// Merged + sorted (newest first) activity feed. Event-type/severity
/// filtering and pagination are applied client-side in the UI.
class AdminActivityFeed {
  const AdminActivityFeed(this.events);

  final List<AdminActivityEvent> events;

  List<AdminActivityEvent> filtered({
    AdminActivityType? type,
    AdminActivitySeverity? severity,
  }) {
    return events
        .where((e) => (type == null || e.type == type) &&
            (severity == null || e.severity == severity))
        .toList();
  }
}

// ---------------------------------------------------------- alerts models

enum AdminAlertSeverity { critical, high, medium, info }

/// One prioritized alert card on the alerts screen.
class AdminAlert {
  const AdminAlert({
    required this.severity,
    required this.title,
    required this.message,
  });

  final AdminAlertSeverity severity;
  final String title;
  final String message;
}

/// Raw counters driving the alerts screen; [alerts] derives the cards.
class AdminAlertsSnapshot {
  const AdminAlertsSnapshot({
    required this.pendingReports,
    required this.reviewingReports,
    required this.reportsToday,
    required this.lowRatingsLast7d,
    required this.blockedUsers,
    required this.pendingRequests,
    required this.totalExchanges,
    required this.activeUsers,
  });

  final int pendingReports;
  final int reviewingReports;
  final int reportsToday;
  final int lowRatingsLast7d;
  final int blockedUsers;
  final int pendingRequests;
  final int totalExchanges;

  /// Users seen in the last 15 minutes.
  final int activeUsers;

  /// Web-parity alert rules, worst severity first.
  List<AdminAlert> get alerts {
    final list = <AdminAlert>[
      if (pendingReports > 0)
        AdminAlert(
          severity: AdminAlertSeverity.critical,
          title: 'Pending moderation queue',
          message: '$pendingReports report(s) are waiting in the moderation '
              'queue. Review them before anything else.',
        ),
      if (reviewingReports > 0)
        AdminAlert(
          severity: AdminAlertSeverity.high,
          title: 'Reports under review',
          message: '$reviewingReports report(s) are currently under review '
              'and still need a resolution.',
        ),
      if (reportsToday >= 5)
        AdminAlert(
          severity: AdminAlertSeverity.high,
          title: 'Reports spike detected',
          message: '$reportsToday new report(s) were created today — above '
              'the normal volume.',
        ),
      if (lowRatingsLast7d >= 5)
        AdminAlert(
          severity: AdminAlertSeverity.medium,
          title: 'Low feedback trend',
          message: '$lowRatingsLast7d rating(s) of 2 stars or lower were '
              'submitted in the last 7 days.',
        ),
      if (blockedUsers >= 3)
        AdminAlert(
          severity: AdminAlertSeverity.medium,
          title: 'Blocked users count',
          message: '$blockedUsers user(s) are currently blocked. Verify each '
              'block is still warranted.',
        ),
    ];
    if (list.isEmpty) {
      list.add(const AdminAlert(
        severity: AdminAlertSeverity.info,
        title: 'No critical alerts',
        message: 'All moderation queues are clear. Nothing needs your '
            'attention right now.',
      ));
    }
    return list;
  }
}

abstract class AdminRepository {
  Future<AdminStats> stats();

  Stream<List<UserProfile>> watchUsers();
  Future<void> setUserBlocked(String uid, bool blocked);
  Future<void> setUserRole(String uid, String role); // promote/demote
  Future<void> deleteUserAccount(String uid);

  /// One-time, rules-sanctioned self-claim of the admin role by the
  /// configured (verified) administrator email. No-op for everyone else.
  Future<void> claimDesignatedAdminRole();

  Stream<List<UserReport>> watchReports();
  /// Web state machine: review | warn | resolve | block | unblock.
  Future<void> reportAction(String reportId, String action);

  Stream<List<Skill>> watchSkills();
  Future<void> setSkillStatus(String skillId, String status);
  Future<void> deleteSkill(String skillId);

  Stream<List<ExchangeRequest>> watchActiveSessions();
  Future<void> forceEndSession(String requestId);

  Future<void> setSetting(String key, bool enabled);

  // ----- Analytics / activity logs / alerts / feedback / exchanges -----

  /// Every exchange request, newest-updated first (exchanges monitor).
  Stream<List<ExchangeRequest>> watchAllRequests();
  Future<List<ExchangeRequest>> getAllRequests();

  /// Everything the analytics screen needs for the last [rangeDays] days
  /// (7 / 14 / 30 / 90), fetched in parallel. Counts are exact; trend and
  /// demand/supply data come from capped document fetches bucketed in Dart.
  Future<AdminAnalytics> analyticsFor(int rangeDays);

  /// Merged activity feed from users / exchangeRequests / reports / reviews
  /// (web computed it on demand from 4 sources — same here). Each source is
  /// fetched once with a bounded limit; event-type/severity filtering and
  /// pagination happen client-side in the provider/UI.
  Future<AdminActivityFeed> activityFeed();

  /// Raw counters driving the alerts screen (pending/reviewing reports,
  /// reports today, low ratings last 7d, blocked users, quick stats).
  Future<AdminAlertsSnapshot> alertsSnapshot();

  /// Every review, newest first (feedback management).
  Stream<List<Review>> watchAllReviews();

  /// Deletes a review and rewinds the reviewed user's rating aggregates
  /// (web parity: deleting a row recomputed the SQL averages automatically).
  Future<void> deleteReview(String reviewId);

  /// Bulk profile resolution for id → user lookups.
  Future<Map<String, UserProfile>> getUsersByIds(Set<String> uids);

  /// Append-only trail of every moderation action (newest first).
  Stream<List<AdminAuditLog>> watchAuditLogs({int limit = 120});

  /// Broadcasts a platform announcement to all registered users.
  Future<int> broadcastAnnouncement({
    required String message,
    required String category,
    String? title,
    String? route,
  });

  /// Realtime stream of past broadcast announcements.
  Stream<List<Map<String, dynamic>>> watchBroadcastAnnouncements({int limit = 20});
}

class FirebaseAdminRepository implements AdminRepository {
  FirebaseAdminRepository(this._bootstrap);

  final FirebaseBootstrap _bootstrap;

  FirebaseFirestore get _db => _bootstrap.firestore;

  /// Append-only moderation trail. Never throws: a failed audit write must
  /// not roll back the moderation action the admin already confirmed, but it
  /// is logged loudly in debug.
  Future<void> _audit({
    required String action,
    required String summary,
    String targetType = '',
    String targetId = '',
  }) async {
    try {
      final user = _bootstrap.auth.currentUser;
      final name = user == null
          ? 'Admin'
          : (await _db.collection('users').doc(user.uid).get())
                  .data()?['name'] as String? ??
              user.email ??
              'Admin';
      await _db.collection('adminActivityLogs').add({
        'actorUid': user?.uid ?? '',
        'actorName': name,
        'action': action,
        'summary': summary,
        'targetType': targetType,
        'targetId': targetId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Audit log skipped ($action): $e');
    }
  }

  @override
  Stream<List<AdminAuditLog>> watchAuditLogs({int limit = 120}) {
    return _db
        .collection('adminActivityLogs')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AdminAuditLog.fromFirestore(d.id, d.data()))
            .toList());
  }

  Future<int> _count(CollectionReference ref,
      {Map<String, Object?>? filters}) async {
    Query query = ref;
    if (filters != null) {
      filters.forEach((field, value) {
        query = query.where(field, isEqualTo: value);
      });
    }
    final snap = await query.count().get();
    return snap.count ?? 0;
  }

  @override
  Future<AdminStats> stats() async {
    // All ten aggregates are independent — issue them in one wave instead
    // of sequential round-trips.
    final users = _db.collection('users');
    final requests = _db.collection('exchangeRequests');
    final now = DateTime.now();
    final fiveMinAgo = now.subtract(const Duration(minutes: 5));
    final counts = await Future.wait<int>([
      _count(users), // 0 total
      _count(users, filters: {'isBlocked': true}), // 1 blocked
      _count(requests, filters: {'status': 'pending'}), // 2
      _count(requests, filters: {'status': 'countered'}), // 3
      _count(requests, filters: {'status': 'accepted'}), // 4
      _count(requests, filters: {'status': 'awaiting_confirmation'}), // 5
      _count(requests, filters: {'status': 'completed'}), // 6
      _count(_db.collection('reports'), filters: {'status': 'pending'}), // 7
      _countFrom(users, field: 'lastSeenAt', bound: fiveMinAgo), // 8 online users
      _count(_db.collection('skills')), // 9 total skills
    ]);
    return AdminStats(
      totalUsers: counts[0],
      blockedUsers: counts[1],
      pendingRequests: counts[2] + counts[3],
      activeExchanges: counts[4] + counts[5],
      completedExchanges: counts[6],
      pendingReports: counts[7],
      onlineUsers: counts[8],
      totalSkills: counts[9],
    );
  }

  @override
  Stream<List<UserProfile>> watchUsers() {
    return _db
        .collection('users')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => UserProfile.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> setUserBlocked(String uid, bool blocked) async {
    final target = await _db.collection('users').doc(uid).get();
    final data = target.data();
    if (data == null) throw const NotFoundFailure('User not found.');
    if (data['role'] == 'super_admin') {
      throw const PermissionFailure('Super admins cannot be blocked.');
    }
    await _db.runTransaction((tx) async {
      tx.update(_db.collection('users').doc(uid), {'isBlocked': blocked});
      tx.set(_db.collection('notifications').doc(), {
        'uid': uid,
        'message': blocked
            ? 'Your account has been blocked by an administrator.'
            : 'Your account has been unblocked. Welcome back!',
        'notifType': 'system',
        'route': '',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    await _audit(
      action: blocked ? 'user.block' : 'user.unblock',
      summary: '${blocked ? 'Blocked' : 'Unblocked'} '
          '${data['name'] ?? uid}',
      targetType: 'user',
      targetId: uid,
    );
  }

  @override
  Future<void> setUserRole(String uid, String role) async {
    if (!const ['user', 'admin'].contains(role)) {
      throw const ValidationFailure('Invalid role.');
    }
    // Defense in depth: the UI only exposes promote/demote to super admins,
    // but a direct repository call must be rejected too.
    final myUid = _bootstrap.auth.currentUser?.uid;
    if (myUid == null) throw const PermissionFailure('Not signed in.');
    final myRole = (await _db.collection('users').doc(myUid).get())
        .data()?['role'] as String?;
    if (myRole != 'super_admin') {
      throw const PermissionFailure('Only super admins can change roles.');
    }
    final target = await _db.collection('users').doc(uid).get();
    final data = target.data();
    if (data == null) throw const NotFoundFailure('User not found.');
    if (data['role'] == 'super_admin') {
      throw const PermissionFailure('Super admin role cannot be changed.');
    }
    await _db.collection('users').doc(uid).update({'role': role});
    await _audit(
      action: role == 'admin' ? 'user.promote' : 'user.demote',
      summary: '${role == 'admin' ? 'Promoted' : 'Demoted'} '
          '${data['name'] ?? uid} to $role',
      targetType: 'user',
      targetId: uid,
    );
  }

  @override
  Future<void> deleteUserAccount(String uid) async {
    final target = await _db.collection('users').doc(uid).get();
    final data = target.data();
    if (data == null) throw const NotFoundFailure('User not found.');
    if (data['role'] == 'super_admin') {
      throw const PermissionFailure('Super admins cannot be deleted.');
    }
    final username = data['username'] as String? ?? '';
    final name = data['name'] as String? ?? username;

    final snaps = await Future.wait([
      _db.collection('userSkills').where('uid', isEqualTo: uid).get(),
      _db.collection('exchangeRequests').where('senderUid', isEqualTo: uid).get(),
      _db.collection('exchangeRequests').where('receiverUid', isEqualTo: uid).get(),
      _db.collection('notifications').where('uid', isEqualTo: uid).get(),
      _db.collection('reports').where('reporterUid', isEqualTo: uid).get(),
      _db.collection('reports').where('targetUid', isEqualTo: uid).get(),
      _db.collection('blocks').where('blockerUid', isEqualTo: uid).get(),
      _db.collection('blocks').where('blockedUid', isEqualTo: uid).get(),
    ]);

    final refs = <DocumentReference<Map<String, dynamic>>>[
      for (final snap in snaps) ...snap.docs.map((d) => d.reference),
    ];

    const chunkLimit = 400;
    for (var i = 0; i < refs.length; i += chunkLimit) {
      final batch = _db.batch();
      for (final ref in refs.sublist(i, (i + chunkLimit).clamp(0, refs.length))) {
        batch.delete(ref);
      }
      await batch.commit();
    }

    final finalBatch = _db.batch();
    if (username.isNotEmpty) {
      finalBatch.delete(_db.collection('usernames').doc(username));
    }
    finalBatch.delete(_db.collection('users').doc(uid));
    await finalBatch.commit();

    await _audit(
      action: 'user.delete',
      summary: 'Permanently deleted user account $name (@$username)',
      targetType: 'user',
      targetId: uid,
    );
  }

  @override
  Future<void> claimDesignatedAdminRole() async {
    final user = _bootstrap.auth.currentUser;
    if (user == null || !AdminAccess.isDesignatedAdmin(user.email)) return;
    final ref = _db.collection('users').doc(user.uid);
    final data = await ref.get();
    final role = data.data()?['role'] as String?;
    if (role == 'admin' || role == 'super_admin') return;
    // firestore.rules permits this write ONLY for the verified designated
    // email and ONLY when `role` is the single affected field.
    await ref.update({'role': 'admin'});
    await _audit(
      action: 'admin.self_claim',
      summary: 'Designated administrator claimed the admin role',
      targetType: 'user',
      targetId: user.uid,
    );
  }

  @override
  Stream<List<UserReport>> watchReports() {
    return _db
        .collection('reports')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => UserReport.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> reportAction(String reportId, String action) async {
    final ref = _db.collection('reports').doc(reportId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Report not found.');
      final report = UserReport.fromFirestore(snap.id, snap.data()!);
      ReportStatus next;
      switch (action) {
        case 'review':
          next = ReportStatus.reviewing;
        case 'resolve':
          next = ReportStatus.resolved;
        case 'warn':
          next = ReportStatus.warned;
        case 'block':
          next = ReportStatus.blocked;
        case 'unblock':
          next = ReportStatus.reviewing;
        default:
          throw const ValidationFailure('Unknown report action.');
      }
      if (!report.status.allowedTransitions().contains(next)) {
        throw const ConflictFailure(
            'This action is not allowed for the current report status.');
      }

      // Block/unblock side effects target the reported user (web parity).
      if (action == 'block' || action == 'unblock') {
        final targetRef = _db.collection('users').doc(report.targetUid);
        final targetSnap = await tx.get(targetRef);
        final isAdminTarget = targetSnap.data()?['role'] != 'user';
        if (isAdminTarget) {
          throw const PermissionFailure(
              'Administrator accounts cannot be blocked.');
        }
        tx.update(targetRef, {'isBlocked': action == 'block'});
      }

      tx.update(ref, {
        'status': next.value,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (action == 'warn' || action == 'block' || action == 'unblock') {
        final message = switch (action) {
          'warn' =>
            'You have received a warning from the SkillSwap team. Please '
                'follow the community guidelines.',
          'block' =>
            'Your account has been blocked because of a report review.',
          _ => 'Your account has been unblocked after review.',
        };
        tx.set(_db.collection('notifications').doc(), {
          'uid': report.targetUid,
          'message': message,
          'notifType': 'system',
          'route': '',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
    await _audit(
      action: 'report.$action',
      summary: 'Report $reportId → $action',
      targetType: 'report',
      targetId: reportId,
    );
  }

  @override
  Stream<List<Skill>> watchSkills() {
    return _db
        .collection('skills')
        .orderBy('nameUpper')
        .limit(300)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => Skill.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> setSkillStatus(String skillId, String status) async {
    if (!const ['active', 'blocked'].contains(status)) {
      throw const ValidationFailure('Invalid skill status.');
    }
    await _db.collection('skills').doc(skillId).update({'status': status});
    await _audit(
      action: status == 'blocked' ? 'skill.block' : 'skill.unblock',
      summary: '${status == 'blocked' ? 'Restricted' : 'Restored'} skill '
          '$skillId',
      targetType: 'skill',
      targetId: skillId,
    );
  }

  @override
  Future<void> deleteSkill(String skillId) async {
    // Web parity: detach the skill from every user, then remove the catalog
    // entry. Requests keep their denormalized skill names, so history stays
    // readable.
    final batch = _db.batch();
    final links = await _db
        .collection('userSkills')
        .where('skillId', isEqualTo: skillId)
        .get();
    for (final link in links.docs) {
      batch.delete(link.reference);
    }
    batch.delete(_db.collection('skills').doc(skillId));
    await batch.commit();
    await _audit(
      action: 'skill.delete',
      summary: 'Deleted skill $skillId and detached it from '
          '${links.docs.length} profile(s)',
      targetType: 'skill',
      targetId: skillId,
    );
  }

  @override
  Stream<List<ExchangeRequest>> watchActiveSessions() {
    return _db
        .collection('exchangeRequests')
        .where('status', whereIn: ['accepted', 'awaiting_confirmation'])
        .orderBy('updatedAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ExchangeRequest.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<void> forceEndSession(String requestId) async {
    final ref = _db.collection('exchangeRequests').doc(requestId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Exchange not found.');
      final r = ExchangeRequest.fromFirestore(snap.id, snap.data()!);
      if (r.sessionCompletedAt != null ||
          (r.status != RequestStatus.accepted &&
              r.status != RequestStatus.awaitingConfirmation)) {
        throw const ConflictFailure('This session is not active.');
      }
      final ts = FieldValue.serverTimestamp();
      tx.update(ref, {
        'status': RequestStatus.terminated.value,
        'sessionCompletedAt': ts,
        'isCompletedBySender': false,
        'isCompletedByReceiver': false,
        'senderConfirmed': false,
        'receiverConfirmed': false,
        'senderLastPingAt': FieldValue.delete(),
        'receiverLastPingAt': FieldValue.delete(),
        'updatedAt': ts,
      });
      final convId =
          Conversation.conversationIdFor(r.senderUid, r.receiverUid);
      tx.set(
          _db
              .collection('conversations')
              .doc(convId)
              .collection('messages')
              .doc(),
          {
            'senderUid': r.senderUid,
            'receiverUid': r.receiverUid,
            'text': '[SYSTEM] Session ended by admin supervision.',
            'messageType': 'system',
            'attachmentUrl': '',
            'attachmentType': '',
            'createdAt': ts,
          });
    });
    await _audit(
      action: 'exchange.force_end',
      summary: 'Force-ended exchange $requestId',
      targetType: 'exchange',
      targetId: requestId,
    );
  }

  @override
  Future<void> setSetting(String key, bool enabled) async {
    await _db
        .collection('platformSettings')
        .doc(key)
        .set({'enabled': enabled});
    await _audit(
      action: 'setting.change',
      summary: '$key set to ${enabled ? 'enabled' : 'disabled'}',
      targetType: 'setting',
      targetId: key,
    );
  }

  // ----- Analytics / activity logs / alerts / feedback / exchanges -----

  /// Cap for the capped document fetches backing the trend buckets.
  static const _maxTrendDocs = 1000;

  /// Cap for the userSkills scan backing the demand vs supply chart.
  static const _maxSkillLinks = 2000;

  /// Bucket index of [date] inside the [rangeStart, rangeStart + days)
  /// window, or null when the date falls outside it.
  static int? _dayIndexOf(DateTime date, DateTime rangeStart, int days) {
    final idx = DateTime(date.year, date.month, date.day)
        .difference(rangeStart)
        .inDays;
    return (idx >= 0 && idx < days) ? idx : null;
  }

  Future<int> _countFrom(
    CollectionReference ref, {
    required String field,
    required Object bound,
  }) async {
    final snap = await ref
        .where(field, isGreaterThanOrEqualTo: bound)
        .count()
        .get();
    return snap.count ?? 0;
  }

  @override
  Stream<List<ExchangeRequest>> watchAllRequests() {
    return _db
        .collection('exchangeRequests')
        .orderBy('updatedAt', descending: true)
        .limit(300)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => ExchangeRequest.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Future<List<ExchangeRequest>> getAllRequests() async {
    final snap = await _db
        .collection('exchangeRequests')
        .orderBy('updatedAt', descending: true)
        .limit(300)
        .get();
    return snap.docs
        .map((d) => ExchangeRequest.fromFirestore(d.id, d.data()))
        .toList();
  }

  @override
  Future<AdminAnalytics> analyticsFor(int rangeDays) async {
    final days = rangeDays < 1 ? 1 : (rangeDays > 90 ? 90 : rangeDays);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rangeStart = today.subtract(Duration(days: days - 1));
    final users = _db.collection('users');
    final requests = _db.collection('exchangeRequests');

    // Capped doc fetches for the trend buckets and the demand chart.
    final requestsF = requests
        .where('updatedAt', isGreaterThanOrEqualTo: rangeStart)
        .limit(_maxTrendDocs)
        .get();
    final newUsersF = users
        .where('createdAt', isGreaterThanOrEqualTo: rangeStart)
        .limit(_maxTrendDocs)
        .get();
    final userSkillsF = _db.collection('userSkills').limit(_maxSkillLinks).get();

    // Exact counts for the metric cards + status distribution.
    final countsF = Future.wait<int>([
      _count(users), // 0 totalUsers
      _countFrom(users,
          field: 'lastSeenAt',
          bound: now.subtract(const Duration(minutes: 15))), // 1 activeUsers
      _count(requests), // 2 totalRequests
      _count(requests, filters: {'status': 'pending'}), // 3
      _count(requests, filters: {'status': 'countered'}), // 4
      _count(requests, filters: {'status': 'accepted'}), // 5
      _count(requests, filters: {'status': 'awaiting_confirmation'}), // 6
      _count(requests, filters: {'status': 'completed'}), // 7
      _count(requests, filters: {'status': 'rejected'}), // 8
      _count(requests, filters: {'status': 'terminated'}), // 9
      _count(_db.collection('reports')), // 10 totalReports
      _count(_db.collection('skills')), // 11 totalSkills
    ]);

    final counts = await countsF;
    final requestSnaps = await requestsF;
    final newUserSnaps = await newUsersF;
    final userSkillSnaps = await userSkillsF;

    // Daily created-request counts over the range.
    final requestCounts = List<int>.filled(days, 0);
    for (final d in requestSnaps.docs) {
      final created = JsonParser.dateOrNull(d.data(), 'createdAt');
      if (created == null) continue;
      final idx = _dayIndexOf(created, rangeStart, days);
      if (idx != null) requestCounts[idx]++;
    }

    // Daily new-user counts + cumulative totals (all-time count minus the
    // users registered after each day).
    final newUserCounts = List<int>.filled(days, 0);
    for (final d in newUserSnaps.docs) {
      final created = JsonParser.dateOrNull(d.data(), 'createdAt');
      if (created == null) continue;
      final idx = _dayIndexOf(created, rangeStart, days);
      if (idx != null) newUserCounts[idx]++;
    }
    final cumulative = List<int>.filled(days, 0);
    var runningTotal = counts[0];
    for (var i = days - 1; i >= 0; i--) {
      cumulative[i] = runningTotal;
      runningTotal -= newUserCounts[i];
    }

    // Demand (wanted) vs supply (offered) tallies grouped by skill.
    final tallies = <String, _SkillTally>{};
    for (final d in userSkillSnaps.docs) {
      final link = UserSkill.fromFirestore(d.id, d.data());
      final tally = tallies.putIfAbsent(link.skillId, _SkillTally.new);
      if (link.kind == SkillKind.wanted) {
        tally.wanted++;
      } else {
        tally.offered++;
      }
      if (tally.fallbackName.isEmpty) tally.fallbackName = link.skillNameUpper;
    }
    final topEntries = tallies.entries.toList()
      ..sort((a, b) {
        final byWanted = b.value.wanted.compareTo(a.value.wanted);
        return byWanted != 0 ? byWanted : b.value.offered.compareTo(a.value.offered);
      });
    final wantedTop = topEntries
        .take(10)
        .where((e) => e.value.wanted > 0)
        .toList(growable: false);

    // Resolve display names from the skills catalog (public read).
    final nameSnaps = await Future.wait(
        wantedTop.map((e) => _db.collection('skills').doc(e.key).get()));
    final skillNames = <String, String>{};
    for (final s in nameSnaps) {
      if (!s.exists) continue;
      final skill = Skill.fromFirestore(s.id, s.data()!);
      skillNames[s.id] = skill.nameDisplay ?? skill.nameUpper;
    }

    return AdminAnalytics(
      rangeDays: days,
      generatedAt: now,
      rangeStart: rangeStart,
      totalUsers: counts[0],
      totalRequests: counts[2],
      completedExchanges: counts[7],
      activeUsers: counts[1],
      pendingRequests: counts[3] + counts[4],
      activeSessions: counts[5] + counts[6],
      totalReports: counts[10],
      totalSkills: counts[11],
      requestsTrend: [
        for (var i = 0; i < days; i++)
          AdminDailyCount(
              day: rangeStart.add(Duration(days: i)), count: requestCounts[i]),
      ],
      newUsersTrend: [
        for (var i = 0; i < days; i++)
          AdminDailyCount(
              day: rangeStart.add(Duration(days: i)), count: newUserCounts[i]),
      ],
      cumulativeUsers: cumulative,
      statusDistribution: AdminStatusDistribution(
        pending: counts[3] + counts[4],
        accepted: counts[5] + counts[6],
        completed: counts[7],
        rejected: counts[8] + counts[9],
      ),
      topSkills: [
        for (final e in wantedTop)
          AdminSkillDemand(
            skillId: e.key,
            name: skillNames[e.key]?.isNotEmpty == true
                ? skillNames[e.key]!
                : (e.value.fallbackName.isNotEmpty
                    ? e.value.fallbackName
                    : e.key),
            wanted: e.value.wanted,
            offered: e.value.offered,
          ),
      ],
    );
  }

  @override
  Future<AdminActivityFeed> activityFeed() async {
    final usersF = _db
        .collection('users')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();
    final requestsF = _db
        .collection('exchangeRequests')
        .orderBy('updatedAt', descending: true)
        .limit(200)
        .get();
    final reportsF = _db
        .collection('reports')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();
    final reviewsF = _db
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .get();

    final snaps = await Future.wait([usersF, requestsF, reportsF, reviewsF]);
    final events = <AdminActivityEvent>[];

    // Registrations.
    for (final d in snaps[0].docs) {
      final u = UserProfile.fromFirestore(d.id, d.data());
      events.add(AdminActivityEvent(
        type: AdminActivityType.registration,
        severity: AdminActivitySeverity.info,
        timestamp: u.createdAt,
        title: 'User registration',
        actor: '@${u.username}',
        details: '${u.name} created an account',
      ));
    }

    // Request updates (success when the exchange completed).
    for (final d in snaps[1].docs) {
      final r = ExchangeRequest.fromFirestore(d.id, d.data());
      events.add(AdminActivityEvent(
        type: AdminActivityType.request,
        severity: r.status == RequestStatus.completed
            ? AdminActivitySeverity.success
            : AdminActivitySeverity.info,
        timestamp: r.updatedAt,
        title: 'Exchange request',
        actor: '${r.senderName} → ${r.receiverName}',
        details: 'Status changed to ${r.status.label}',
      ));
    }

    // User reports (warning unless resolved).
    for (final d in snaps[2].docs) {
      final report = UserReport.fromFirestore(d.id, d.data());
      events.add(AdminActivityEvent(
        type: AdminActivityType.report,
        severity: report.status == ReportStatus.resolved
            ? AdminActivitySeverity.info
            : AdminActivitySeverity.warning,
        timestamp: report.createdAt,
        title: 'User report',
        actor: report.reporterName ?? 'User',
        details:
            'Reported ${report.targetName ?? 'user'} for ${report.reason.label}',
      ));
    }

    // Feedback (warning for ratings of 2 or lower).
    for (final d in snaps[3].docs) {
      final review = Review.fromFirestore(d.id, d.data());
      events.add(AdminActivityEvent(
        type: AdminActivityType.feedback,
        severity: review.rating <= 2
            ? AdminActivitySeverity.warning
            : AdminActivitySeverity.info,
        timestamp: review.createdAt,
        title: 'Feedback submitted',
        actor: review.fromUserName ?? 'User',
        details: 'Submitted ${review.rating}/5 rating',
      ));
    }

    // Newest first; events without a timestamp sink to the bottom.
    events.sort((a, b) {
      final at = a.timestamp ?? DateTime(2000);
      final bt = b.timestamp ?? DateTime(2000);
      return bt.compareTo(at);
    });
    return AdminActivityFeed(events);
  }

  @override
  Future<AdminAlertsSnapshot> alertsSnapshot() async {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final sevenDaysAgo = startOfToday.subtract(const Duration(days: 6));
    final reports = _db.collection('reports');
    final requests = _db.collection('exchangeRequests');
    final users = _db.collection('users');

    // Reviews from the last 7 days, filtered for low ratings in Dart
    // (a createdAt range + rating filter would need a composite index).
    final reviewsF = _db
        .collection('reviews')
        .where('createdAt', isGreaterThanOrEqualTo: sevenDaysAgo)
        .limit(500)
        .get();
    final countsF = Future.wait<int>([
      _count(reports, filters: {'status': 'pending'}), // 0
      _count(reports, filters: {'status': 'reviewing'}), // 1
      _countFrom(reports, field: 'createdAt', bound: startOfToday), // 2
      _count(users, filters: {'isBlocked': true}), // 3
      _count(requests, filters: {'status': 'pending'}), // 4
      _count(requests, filters: {'status': 'countered'}), // 5
      _count(requests), // 6 total exchanges
      _countFrom(users,
          field: 'lastSeenAt',
          bound: now.subtract(const Duration(minutes: 15))), // 7
    ]);

    final counts = await countsF;
    final reviewSnaps = await reviewsF;
    final lowRatings = reviewSnaps.docs
        .where((d) => JsonParser.intOf(d.data(), 'rating') <= 2)
        .length;

    return AdminAlertsSnapshot(
      pendingReports: counts[0],
      reviewingReports: counts[1],
      reportsToday: counts[2],
      lowRatingsLast7d: lowRatings,
      blockedUsers: counts[3],
      pendingRequests: counts[4] + counts[5],
      totalExchanges: counts[6],
      activeUsers: counts[7],
    );
  }

  @override
  Stream<List<Review>> watchAllReviews() {
    return _db
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => Review.fromFirestore(d.id, d.data())).toList());
  }

  @override
  Future<void> deleteReview(String reviewId) async {
    final ref = _db.collection('reviews').doc(reviewId);
    var deletedRating = 0;
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) throw const NotFoundFailure('Review not found.');
      final review = Review.fromFirestore(snap.id, snap.data()!);
      deletedRating = review.rating;
      tx.delete(ref);
      // Rewind the denormalized aggregates so averages stay correct.
      tx.update(_db.collection('users').doc(review.toUid), {
        'ratingSum': FieldValue.increment(-review.rating),
        'ratingCount': FieldValue.increment(-1),
      });
    });
    await _audit(
      action: 'review.delete',
      summary: 'Deleted a $deletedRating-star review',
      targetType: 'review',
      targetId: reviewId,
    );
  }

  @override
  Future<Map<String, UserProfile>> getUsersByIds(Set<String> uids) async {
    final ids = uids.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return const {};
    // One `whereIn` query per ten ids instead of one document read per id —
    // the feedback screen resolves a name for every review row.
    const chunkSize = 10;
    final snaps = await Future.wait([
      for (var i = 0; i < ids.length; i += chunkSize)
        _db
            .collection('users')
            .where(FieldPath.documentId,
                whereIn: ids.sublist(i, (i + chunkSize).clamp(0, ids.length)))
            .get(),
    ]);
    return {
      for (final snap in snaps)
        for (final d in snap.docs)
          d.id: UserProfile.fromFirestore(d.id, d.data()),
    };
  }

  @override
  Future<int> broadcastAnnouncement({
    required String message,
    required String category,
    String? title,
    String? route,
  }) async {
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Announcement message cannot be empty.');
    }

    final effectiveMessage = (title != null && title.trim().isNotEmpty)
        ? '${title.trim()}: $trimmed'
        : trimmed;

    final usersSnap = await _db.collection('users').get();
    final users = usersSnap.docs;
    if (users.isEmpty) return 0;

    // 1. Save to announcements collection for historical tracking
    await _db.collection('announcements').add({
      'title': title?.trim() ?? '',
      'message': trimmed,
      'category': category,
      'route': route ?? '/notifications',
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': _bootstrap.auth.currentUser?.uid ?? '',
      'recipientCount': users.length,
    });

    // 2. Deliver notification to every user in Firestore batches of up to 450
    const batchSize = 450;
    for (var i = 0; i < users.length; i += batchSize) {
      final chunk = users.sublist(i, (i + batchSize).clamp(0, users.length));
      final batch = _db.batch();
      for (final doc in chunk) {
        final notifRef = _db.collection('notifications').doc();
        batch.set(notifRef, {
          'uid': doc.id,
          'message': effectiveMessage,
          'notifType': 'announcement',
          'route': route ?? '/notifications',
          'isRead': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }

    // 3. Log audit event
    await _audit(
      action: 'announcement.broadcast',
      summary: 'Broadcasted "$category" announcement to ${users.length} users',
      targetType: 'platform',
    );

    return users.length;
  }

  @override
  Stream<List<Map<String, dynamic>>> watchBroadcastAnnouncements({int limit = 20}) {
    return _db
        .collection('announcements')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              data['id'] = d.id;
              return data;
            }).toList());
  }
}

/// Running wanted/offered counters while grouping userSkills by skillId.
class _SkillTally {
  int wanted = 0;
  int offered = 0;
  String fallbackName = '';
}
