import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/constants/app_constants.dart';

/// Runtime feature flags mirrored from the web platform_settings table.
class PlatformSettings {
  const PlatformSettings({
    this.allowNewRegistrations = true,
    this.allowUserReports = true,
    this.allowSessionCreation = true,
    this.autoExpireInactiveSessions = true,
    this.allowRatingAfterSession = true,
    this.requireFeedbackSubmission = false,
  });

  final bool allowNewRegistrations;
  final bool allowUserReports;
  final bool allowSessionCreation;
  final bool autoExpireInactiveSessions;
  final bool allowRatingAfterSession;
  final bool requireFeedbackSubmission;

  static const defaults = PlatformSettings();

  static PlatformSettings fromDocs(
      List<DocumentSnapshot<Map<String, dynamic>>> docs) {
    var s = defaults;
    for (final doc in docs) {
      if (!doc.exists) continue;
      // Only an explicit `enabled: false` disables a flag. A settings doc that
      // exists but is missing the field (or has a typo'd key) used to be read
      // as "disabled", silently turning the feature off for everybody.
      final enabled = doc.data()?['enabled'] != false;
      switch (doc.id) {
        case AppConstants.settingAllowNewRegistrations:
          s = _copy(s, allowNewRegistrations: enabled);
        case AppConstants.settingAllowUserReports:
          s = _copy(s, allowUserReports: enabled);
        case AppConstants.settingAllowSessionCreation:
          s = _copy(s, allowSessionCreation: enabled);
        case AppConstants.settingAutoExpireInactiveSessions:
          s = _copy(s, autoExpireInactiveSessions: enabled);
        case AppConstants.settingAllowRatingAfterSession:
          s = _copy(s, allowRatingAfterSession: enabled);
        case AppConstants.settingRequireFeedbackSubmission:
          s = _copy(s, requireFeedbackSubmission: enabled);
      }
    }
    return s;
  }

  static PlatformSettings _copy(
    PlatformSettings s, {
    bool? allowNewRegistrations,
    bool? allowUserReports,
    bool? allowSessionCreation,
    bool? autoExpireInactiveSessions,
    bool? allowRatingAfterSession,
    bool? requireFeedbackSubmission,
  }) {
    return PlatformSettings(
      allowNewRegistrations:
          allowNewRegistrations ?? s.allowNewRegistrations,
      allowUserReports: allowUserReports ?? s.allowUserReports,
      allowSessionCreation: allowSessionCreation ?? s.allowSessionCreation,
      autoExpireInactiveSessions:
          autoExpireInactiveSessions ?? s.autoExpireInactiveSessions,
      allowRatingAfterSession:
          allowRatingAfterSession ?? s.allowRatingAfterSession,
      requireFeedbackSubmission:
          requireFeedbackSubmission ?? s.requireFeedbackSubmission,
    );
  }
}

abstract class SettingsRepository {
  Future<PlatformSettings> current();
  Stream<PlatformSettings> watch();
}

class FirebaseSettingsRepository implements SettingsRepository {
  FirebaseSettingsRepository(this._db);

  final FirebaseFirestore _db;

  static const _keys = [
    AppConstants.settingAllowNewRegistrations,
    AppConstants.settingAllowUserReports,
    AppConstants.settingAllowSessionCreation,
    AppConstants.settingAutoExpireInactiveSessions,
    AppConstants.settingAllowRatingAfterSession,
    AppConstants.settingRequireFeedbackSubmission,
  ];

  @override
  Future<PlatformSettings> current() async {
    final snap = await _db
        .collection('platformSettings')
        .where(FieldPath.documentId, whereIn: _keys)
        .get();
    return PlatformSettings.fromDocs(snap.docs);
  }

  @override
  Stream<PlatformSettings> watch() {
    return _db
        .collection('platformSettings')
        .snapshots()
        .map((snap) => PlatformSettings.fromDocs(snap.docs));
  }
}
