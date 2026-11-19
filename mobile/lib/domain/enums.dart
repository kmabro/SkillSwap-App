/// Domain enums. Each carries the exact string value stored in Firestore so
/// serialization is stable, mirroring the web application's vocabulary.
library;


enum AvailabilityStatus {
  available('Available'),
  busy('Busy'),
  unavailable('Unavailable');

  const AvailabilityStatus(this.label);
  final String label;

  /// Boolean availability mirrors the web app: only "Available" counts.
  bool get isAvailable => this == AvailabilityStatus.available;

  static AvailabilityStatus fromLabel(String? label) {
    return AvailabilityStatus.values.firstWhere(
      (v) => v.label.toLowerCase() == (label ?? '').trim().toLowerCase(),
      orElse: () => AvailabilityStatus.available,
    );
  }
}

enum SkillLevel {
  beginner('Beginner', 1),
  intermediate('Intermediate', 2),
  expert('Expert', 3);

  const SkillLevel(this.label, this.weight);
  final String label;
  final int weight;

  static SkillLevel fromLabel(String? label) {
    return SkillLevel.values.firstWhere(
      (v) => v.label.toLowerCase() == (label ?? '').trim().toLowerCase(),
      orElse: () => SkillLevel.beginner,
    );
  }
}

enum SkillKind {
  offered('offered', 'Intermediate'),
  wanted('wanted', 'Beginner');

  const SkillKind(this.value, this.defaultLevelLabel);
  final String value;
  final String defaultLevelLabel;

  static SkillKind fromValue(String? value) {
    return SkillKind.values.firstWhere(
      (v) => v.value == value,
      orElse: () => SkillKind.offered,
    );
  }
}

/// Full request status vocabulary from the web app's CHECK constraint.
enum RequestStatus {
  pending('pending', 'Pending'),
  countered('countered', 'Needs Response'),
  accepted('accepted', 'Accepted'),
  rejected('rejected', 'Rejected'),
  awaitingConfirmation('awaiting_confirmation', 'Awaiting Confirmation'),
  completed('completed', 'Completed'),
  terminated('terminated', 'Terminated');

  const RequestStatus(this.value, this.label);
  final String value;
  final String label;

  static RequestStatus fromValue(String? value) {
    return RequestStatus.values.firstWhere(
      (v) => v.value == value,
      orElse: () => RequestStatus.pending,
    );
  }

  bool get blocksNewRequest =>
      this == RequestStatus.pending ||
      this == RequestStatus.countered ||
      this == RequestStatus.accepted ||
      this == RequestStatus.awaitingConfirmation;

  bool get isAcceptedLike =>
      this == RequestStatus.accepted ||
      this == RequestStatus.awaitingConfirmation;
}

enum ReportStatus {
  pending('pending'),
  reviewing('reviewing'),
  warned('warned'),
  resolved('resolved'),
  blocked('blocked');

  const ReportStatus(this.value);
  final String value;

  static ReportStatus fromValue(String? value) {
    return ReportStatus.values.firstWhere(
      (v) => v.value == value,
      orElse: () => ReportStatus.pending,
    );
  }

  /// Admin action state machine from the web app (handle_report_action).
  Set<ReportStatus> allowedTransitions() {
    switch (this) {
      case ReportStatus.pending:
        return {ReportStatus.reviewing, ReportStatus.blocked};
      case ReportStatus.reviewing:
        return {ReportStatus.resolved, ReportStatus.warned, ReportStatus.blocked};
      case ReportStatus.warned:
      case ReportStatus.resolved:
        return {}; // terminal
      case ReportStatus.blocked:
        return {ReportStatus.reviewing};
    }
  }
}

enum ReportReason {
  spam('Spam'),
  abuse('Abuse'),
  fake('Fake'),
  other('Other');

  const ReportReason(this.label);
  final String label;

  static ReportReason? fromLabel(String? label) {
    if (label == null) return null;
    for (final r in ReportReason.values) {
      if (r.label.toLowerCase() == label.trim().toLowerCase()) return r;
    }
    return null;
  }
}

enum NotificationType {
  request('request'),
  completionConfirmation('completion_confirmation'),
  rating('rating'),
  newMatch('new_match'),
  announcement('announcement'),
  system('system');

  const NotificationType(this.value);
  final String value;

  static NotificationType fromValue(String? value) {
    return NotificationType.values.firstWhere(
      (v) => v.value == value,
      orElse: () => NotificationType.system,
    );
  }
}

enum MessageType { user, system }

enum SortOption { best, latest, rating, availability }
