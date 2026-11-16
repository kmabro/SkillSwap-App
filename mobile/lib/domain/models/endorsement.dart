import '../json_parser.dart';

/// A skill endorsement ("I vouch for this person's Python") — created only
/// by partners of a completed exchange, one per skill per endorser.
/// Document id: `{toUid}_{skillId}_{fromUid}`.
class Endorsement {
  const Endorsement({
    required this.fromUid,
    required this.fromName,
    required this.toUid,
    required this.skillId,
    required this.skillNameUpper,
    required this.exchangeRequestId,
    this.createdAt,
  });

  final String fromUid;
  final String fromName;
  final String toUid;
  final String skillId;
  final String skillNameUpper;
  final String exchangeRequestId;
  final DateTime? createdAt;

  String get documentId => '${toUid}_${skillId}_$fromUid';

  factory Endorsement.fromFirestore(String id, Map<String, dynamic> map) =>
      Endorsement(
        fromUid: JsonParser.str(map, 'fromUid'),
        fromName: JsonParser.str(map, 'fromName'),
        toUid: JsonParser.str(map, 'toUid'),
        skillId: JsonParser.str(map, 'skillId'),
        skillNameUpper: JsonParser.str(map, 'skillNameUpper'),
        exchangeRequestId: JsonParser.str(map, 'exchangeRequestId'),
        createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      );

  Map<String, dynamic> toFirestore() => {
        'fromUid': fromUid,
        'fromName': fromName,
        'toUid': toUid,
        'skillId': skillId,
        'skillNameUpper': skillNameUpper,
        'exchangeRequestId': exchangeRequestId,
      };
}
