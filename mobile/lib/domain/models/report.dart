import '../enums.dart';
import '../json_parser.dart';

/// User report (`reports/{id}`) with the admin action state machine.
class UserReport {
  const UserReport({
    required this.id,
    required this.reporterUid,
    required this.targetUid,
    required this.reason,
    required this.status,
    this.description = '',
    this.attachments = const [],
    this.reporterName,
    this.targetName,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String reporterUid;
  final String targetUid;
  final ReportReason reason;
  final ReportStatus status;
  final String description;
  final List<String> attachments;
  final String? reporterName;
  final String? targetName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// One active report per (reporter, target) while pending/reviewing.
  bool get isActive => status == ReportStatus.pending || status == ReportStatus.reviewing;

  UserReport copyWith({ReportStatus? status, DateTime? updatedAt}) => UserReport(
        id: id,
        reporterUid: reporterUid,
        targetUid: targetUid,
        reason: reason,
        status: status ?? this.status,
        description: description,
        attachments: attachments,
        reporterName: reporterName,
        targetName: targetName,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  factory UserReport.fromFirestore(String id, Map<String, dynamic> map) {
    return UserReport(
      id: id,
      reporterUid: JsonParser.str(map, 'reporterUid'),
      targetUid: JsonParser.str(map, 'targetUid'),
      reason: ReportReason.values.firstWhere(
        (r) => r.label == JsonParser.str(map, 'reason', 'Other'),
        orElse: () => ReportReason.other,
      ),
      status: ReportStatus.fromValue(JsonParser.str(map, 'status', 'pending')),
      description: JsonParser.str(map, 'description'),
      attachments: JsonParser.strList(map, 'attachments'),
      reporterName: JsonParser.strOrNull(map, 'reporterName'),
      targetName: JsonParser.strOrNull(map, 'targetName'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      updatedAt: JsonParser.dateOrNull(map, 'updatedAt'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'reporterUid': reporterUid,
        'targetUid': targetUid,
        'reason': reason.label,
        'status': status.value,
        'description': description,
        'attachments': attachments,
        'reporterName': reporterName ?? '',
        'targetName': targetName ?? '',
        'createdAt': createdAt?.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
      };
}

/// Blocked-user link (`blocks/{blockerUid}_blockedUid`).
class BlockedUser {
  const BlockedUser({
    required this.blockerUid,
    required this.blockedUid,
    this.createdAt,
  });

  final String blockerUid;
  final String blockedUid;
  final DateTime? createdAt;

  static String documentIdFor(String blockerUid, String blockedUid) =>
      '${blockerUid}_$blockedUid';

  factory BlockedUser.fromFirestore(String id, Map<String, dynamic> map) {
    final parts = id.split('_');
    return BlockedUser(
      blockerUid: JsonParser.str(map, 'blockerUid',
          parts.isNotEmpty ? parts.first : ''),
      blockedUid: JsonParser.str(map, 'blockedUid',
          parts.length > 1 ? parts[1] : ''),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'blockerUid': blockerUid,
        'blockedUid': blockedUid,
        'createdAt': createdAt?.toIso8601String(),
      };
}
