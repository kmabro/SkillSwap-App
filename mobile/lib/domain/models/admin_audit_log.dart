import '../json_parser.dart';

/// One moderation action, written to `adminActivityLogs` every time an admin
/// changes something.
///
/// Append-only by rule: no admin can edit or delete an audit row, so the trail
/// stays trustworthy even if an account is compromised later.
class AdminAuditLog {
  const AdminAuditLog({
    required this.id,
    required this.actorUid,
    required this.actorName,
    required this.action,
    required this.summary,
    this.targetType = '',
    this.targetId = '',
    this.createdAt,
  });

  final String id;
  final String actorUid;
  final String actorName;

  /// Machine-readable verb: `user.block`, `report.resolve`, `skill.delete`, …
  final String action;

  /// Human-readable one-liner shown in the timeline.
  final String summary;

  /// `user` | `report` | `skill` | `exchange` | `review` | `setting` | `push`.
  final String targetType;
  final String targetId;
  final DateTime? createdAt;

  String get verb => action.split('.').last;

  String get area => action.split('.').first;

  factory AdminAuditLog.fromFirestore(String id, Map<String, dynamic> map) {
    return AdminAuditLog(
      id: id,
      actorUid: JsonParser.str(map, 'actorUid'),
      actorName: JsonParser.str(map, 'actorName', 'Admin'),
      action: JsonParser.str(map, 'action', 'unknown'),
      summary: JsonParser.str(map, 'summary'),
      targetType: JsonParser.str(map, 'targetType'),
      targetId: JsonParser.str(map, 'targetId'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
    );
  }
}
