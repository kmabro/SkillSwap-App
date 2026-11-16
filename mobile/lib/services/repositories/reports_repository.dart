import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/logic/validators.dart';
import '../../domain/models/report.dart';
import '../firebase/firebase_bootstrap.dart';
import 'settings_repository.dart';

abstract class ReportsRepository {
  Future<void> submitReport({
    required String reporterUid,
    required String targetUid,
    required String reasonLabel,
    String description = '',
    List<String> attachmentUrls = const [],
  });

  Future<bool> hasActiveReport(String reporterUid, String targetUid);

  /// Uids I have reported whose case is still open (pending/reviewing).
  /// Their profiles are hidden from Explore and suggestions until moderation
  /// resolves the report, so the reporter is not confronted with them again.
  Stream<Set<String>> watchActiveReportTargets(String reporterUid);
}

class FirebaseReportsRepository implements ReportsRepository {
  FirebaseReportsRepository(this._bootstrap, this._settings);

  final FirebaseBootstrap _bootstrap;
  final SettingsRepository _settings;

  FirebaseFirestore get _db => _bootstrap.firestore;

  /// Client-side abuse guard: a report is a strong action against another
  /// person, so one account cannot fire off a burst of them. Server-side rules
  /// cannot rate-limit, and the admin queue is reviewed by humans.
  static const _maxReportsPerDay = 3;
  static const _minGapBetweenReports = Duration(minutes: 5);

  Future<void> _enforceReportRateLimit(String reporterUid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'report_times_$reporterUid';
    final now = DateTime.now();
    final recent = (prefs.getStringList(key) ?? const <String>[])
        .map(DateTime.tryParse)
        .whereType<DateTime>()
        .where((t) => now.difference(t) < const Duration(days: 1))
        .toList()
      ..sort();

    if (recent.length >= _maxReportsPerDay) {
      throw const UnavailableFailure(
          'You have already sent several reports today. Our team reviews every '
          'report within 24 hours — please wait before sending another.');
    }
    if (recent.isNotEmpty && now.difference(recent.last) < _minGapBetweenReports) {
      throw const UnavailableFailure(
          'You just sent a report. Give it a few minutes before reporting '
          'again.');
    }

    recent.add(now);
    await prefs.setStringList(
      key,
      [for (final t in recent) t.toIso8601String()],
    );
  }

  @override
  Future<bool> hasActiveReport(String reporterUid, String targetUid) async {
    final snap = await _db
        .collection('reports')
        .where('reporterUid', isEqualTo: reporterUid)
        .where('targetUid', isEqualTo: targetUid)
        .where('status', whereIn: ['pending', 'reviewing'])
        .get();
    return snap.docs.isNotEmpty;
  }

  @override
  Stream<Set<String>> watchActiveReportTargets(String reporterUid) {
    // Filtered client-side on purpose: `reporterUid ==` plus a `status in`
    // clause would need a composite index for a query that returns a handful
    // of documents anyway.
    return _db
        .collection('reports')
        .where('reporterUid', isEqualTo: reporterUid)
        .snapshots()
        .map((snap) => {
              for (final doc in snap.docs)
                if (const ['pending', 'reviewing']
                    .contains(doc.data()['status']))
                  if ((doc.data()['targetUid'] as String?)?.isNotEmpty ?? false)
                    doc.data()['targetUid'] as String,
            });
  }

  @override
  Future<void> submitReport({
    required String reporterUid,
    required String targetUid,
    required String reasonLabel,
    String description = '',
    List<String> attachmentUrls = const [],
  }) async {
    if (reporterUid == targetUid) {
      throw const ValidationFailure('You cannot report yourself.');
    }
    await _enforceReportRateLimit(reporterUid);
    final reason = ReportReason.values.firstWhere(
      (r) => r.label.toLowerCase() == reasonLabel.trim().toLowerCase(),
      orElse: () => ReportReason.other,
    );
    final descError = Validators.reportDescription(description);
    if (descError != null) throw ValidationFailure(descError);

    final settings = await _settings.current();
    if (!settings.allowUserReports) {
      throw const PermissionFailure(
          'User reports are currently disabled by the administrator.');
    }

    final reporterDoc = await _db.collection('users').doc(reporterUid).get();
    final targetDoc = await _db.collection('users').doc(targetUid).get();
    if (!reporterDoc.exists || !targetDoc.exists) {
      throw const NotFoundFailure('User not found.');
    }

    // One active report per (reporter, target) — web parity. Checked before
    // the transaction: the Dart Firestore API can only `tx.get()` a single
    // document, not a query.
    final active = await _db
        .collection('reports')
        .where('reporterUid', isEqualTo: reporterUid)
        .where('targetUid', isEqualTo: targetUid)
        .where('status', whereIn: ['pending', 'reviewing'])
        .get();
    if (active.docs.isNotEmpty) {
      throw const ConflictFailure(
          'You already have an active report about this user.');
    }

    final report = UserReport(
      id: '',
      reporterUid: reporterUid,
      targetUid: targetUid,
      reason: reason,
      status: ReportStatus.pending,
      description: description.trim(),
      attachments: attachmentUrls,
      reporterName: reporterDoc.data()?['name'] as String?,
      targetName: targetDoc.data()?['name'] as String?,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final data = report.toFirestore();
    data['createdAt'] = FieldValue.serverTimestamp();
    data['updatedAt'] = FieldValue.serverTimestamp();
    await _db.collection('reports').add(data);
  }
}
