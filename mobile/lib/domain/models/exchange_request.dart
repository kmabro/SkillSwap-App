import '../enums.dart';
import '../json_parser.dart';
import 'learning_plan.dart';

/// Exchange request document (`exchangeRequests/{id}`) with the full status
/// lifecycle and session fields from the web app.
class ExchangeRequest {
  const ExchangeRequest({
    required this.id,
    required this.senderUid,
    required this.receiverUid,
    required this.senderName,
    required this.receiverName,
    required this.offeredSkillId,
    required this.offeredSkillName,
    required this.requestedSkillId,
    required this.requestedSkillName,
    this.finalOfferedSkillId,
    this.finalOfferedSkillName,
    this.finalRequestedSkillId,
    this.finalRequestedSkillName,
    this.status = RequestStatus.pending,
    this.isCompletedBySender = false,
    this.isCompletedByReceiver = false,
    this.senderConfirmed = false,
    this.receiverConfirmed = false,
    this.ratedBySender = false,
    this.ratedByReceiver = false,
    this.sessionRoom,
    this.sessionLink,
    this.sessionScheduledFor,
    this.sessionProposedBy,
    this.sessionConfirmedAt,
    this.sessionStartedAt,
    this.sessionCompletedAt,
    this.senderLastPingAt,
    this.receiverLastPingAt,
    this.createdAt,
    this.updatedAt,
    this.lastActivityAt,
    this.learningPlan,
    this.sessionRecap,
  });

  final String id;
  final String senderUid;
  final String receiverUid;
  final String senderName;
  final String receiverName;

  // Original proposal (sender's offer / sender's ask).
  final String offeredSkillId;
  final String offeredSkillName;
  final String requestedSkillId;
  final String requestedSkillName;

  // Locked after accept/counter (null until then).
  final String? finalOfferedSkillId;
  final String? finalOfferedSkillName;
  final String? finalRequestedSkillId;
  final String? finalRequestedSkillName;

  final RequestStatus status;

  // Completion handshake flags.
  final bool isCompletedBySender;
  final bool isCompletedByReceiver;
  final bool senderConfirmed;
  final bool receiverConfirmed;

  // Rating eligibility flags.
  final bool ratedBySender;
  final bool ratedByReceiver;

  // Session fields.
  final String? sessionRoom;
  final String? sessionLink;
  final DateTime? sessionScheduledFor;
  final String? sessionProposedBy;
  final DateTime? sessionConfirmedAt;
  final DateTime? sessionStartedAt;
  final DateTime? sessionCompletedAt;
  final DateTime? senderLastPingAt;
  final DateTime? receiverLastPingAt;

  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastActivityAt;

  /// AI-generated 4-week curriculum (present once generated).
  final LearningPlan? learningPlan;

  /// AI-generated session recap, written once the exchange completes.
  final String? sessionRecap;

  bool involves(String uid) => uid == senderUid || uid == receiverUid;

  bool isSender(String uid) => uid == senderUid;

  /// The skill the sender will actually teach once finalized (counter-proof).
  String get effectiveOfferedSkillName =>
      (finalOfferedSkillName != null && finalOfferedSkillName!.isNotEmpty)
          ? finalOfferedSkillName!
          : offeredSkillName;

  String get effectiveRequestedSkillName =>
      (finalRequestedSkillName != null && finalRequestedSkillName!.isNotEmpty)
          ? finalRequestedSkillName!
          : requestedSkillName;

  String get effectiveOfferedSkillId =>
      (finalOfferedSkillId != null && finalOfferedSkillId!.isNotEmpty)
          ? finalOfferedSkillId!
          : offeredSkillId;

  String get effectiveRequestedSkillId =>
      (finalRequestedSkillId != null && finalRequestedSkillId!.isNotEmpty)
          ? finalRequestedSkillId!
          : requestedSkillId;

  /// First non-null activity signal, mirroring the auto-expire COALESCE.
  DateTime? get effectiveLastActivity =>
      senderLastPingAt ??
      receiverLastPingAt ??
      sessionStartedAt ??
      sessionConfirmedAt ??
      updatedAt ??
      lastActivityAt ??
      createdAt;

  ExchangeRequest copyWith({
    RequestStatus? status,
    String? finalOfferedSkillId,
    String? finalOfferedSkillName,
    String? finalRequestedSkillId,
    String? finalRequestedSkillName,
    bool? isCompletedBySender,
    bool? isCompletedByReceiver,
    bool? senderConfirmed,
    bool? receiverConfirmed,
    bool? ratedBySender,
    bool? ratedByReceiver,
    String? sessionRoom,
    String? sessionLink,
    DateTime? sessionScheduledFor,
    String? sessionProposedBy,
    DateTime? sessionConfirmedAt,
    DateTime? sessionStartedAt,
    DateTime? sessionCompletedAt,
    DateTime? senderLastPingAt,
    DateTime? receiverLastPingAt,
    DateTime? updatedAt,
    DateTime? lastActivityAt,
    LearningPlan? learningPlan,
    String? sessionRecap,
  }) {
    return ExchangeRequest(
      id: id,
      senderUid: senderUid,
      receiverUid: receiverUid,
      senderName: senderName,
      receiverName: receiverName,
      offeredSkillId: offeredSkillId,
      offeredSkillName: offeredSkillName,
      requestedSkillId: requestedSkillId,
      requestedSkillName: requestedSkillName,
      finalOfferedSkillId: finalOfferedSkillId ?? this.finalOfferedSkillId,
      finalOfferedSkillName: finalOfferedSkillName ?? this.finalOfferedSkillName,
      finalRequestedSkillId: finalRequestedSkillId ?? this.finalRequestedSkillId,
      finalRequestedSkillName:
          finalRequestedSkillName ?? this.finalRequestedSkillName,
      status: status ?? this.status,
      isCompletedBySender: isCompletedBySender ?? this.isCompletedBySender,
      isCompletedByReceiver:
          isCompletedByReceiver ?? this.isCompletedByReceiver,
      senderConfirmed: senderConfirmed ?? this.senderConfirmed,
      receiverConfirmed: receiverConfirmed ?? this.receiverConfirmed,
      ratedBySender: ratedBySender ?? this.ratedBySender,
      ratedByReceiver: ratedByReceiver ?? this.ratedByReceiver,
      sessionRoom: sessionRoom ?? this.sessionRoom,
      sessionLink: sessionLink ?? this.sessionLink,
      sessionScheduledFor: sessionScheduledFor ?? this.sessionScheduledFor,
      sessionProposedBy: sessionProposedBy ?? this.sessionProposedBy,
      sessionConfirmedAt: sessionConfirmedAt ?? this.sessionConfirmedAt,
      sessionStartedAt: sessionStartedAt ?? this.sessionStartedAt,
      sessionCompletedAt: sessionCompletedAt ?? this.sessionCompletedAt,
      senderLastPingAt: senderLastPingAt ?? this.senderLastPingAt,
      receiverLastPingAt: receiverLastPingAt ?? this.receiverLastPingAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastActivityAt: lastActivityAt ?? this.lastActivityAt,
      // Without these, every lifecycle transition silently dropped the AI
      // learning plan and session recap generated earlier in the exchange.
      learningPlan: learningPlan ?? this.learningPlan,
      sessionRecap: sessionRecap ?? this.sessionRecap,
    );
  }

  factory ExchangeRequest.fromFirestore(String id, Map<String, dynamic> map) {
    return ExchangeRequest(
      id: id,
      senderUid: JsonParser.str(map, 'senderUid'),
      receiverUid: JsonParser.str(map, 'receiverUid'),
      senderName: JsonParser.str(map, 'senderName'),
      receiverName: JsonParser.str(map, 'receiverName'),
      offeredSkillId: JsonParser.str(map, 'offeredSkillId'),
      offeredSkillName: JsonParser.str(map, 'offeredSkillName'),
      requestedSkillId: JsonParser.str(map, 'requestedSkillId'),
      requestedSkillName: JsonParser.str(map, 'requestedSkillName'),
      finalOfferedSkillId: JsonParser.strOrNull(map, 'finalOfferedSkillId'),
      finalOfferedSkillName: JsonParser.strOrNull(map, 'finalOfferedSkillName'),
      finalRequestedSkillId: JsonParser.strOrNull(map, 'finalRequestedSkillId'),
      finalRequestedSkillName:
          JsonParser.strOrNull(map, 'finalRequestedSkillName'),
      status: RequestStatus.fromValue(JsonParser.str(map, 'status', 'pending')),
      isCompletedBySender: JsonParser.boolOf(map, 'isCompletedBySender'),
      isCompletedByReceiver: JsonParser.boolOf(map, 'isCompletedByReceiver'),
      senderConfirmed: JsonParser.boolOf(map, 'senderConfirmed'),
      receiverConfirmed: JsonParser.boolOf(map, 'receiverConfirmed'),
      ratedBySender: JsonParser.boolOf(map, 'ratedBySender') ||
          JsonParser.boolOf(map, 'sender_rated'),
      ratedByReceiver: JsonParser.boolOf(map, 'ratedByReceiver') ||
          JsonParser.boolOf(map, 'receiver_rated'),
      sessionRoom: JsonParser.strOrNull(map, 'sessionRoom'),
      sessionLink: JsonParser.strOrNull(map, 'sessionLink'),
      sessionScheduledFor: JsonParser.dateOrNull(map, 'sessionScheduledFor'),
      sessionProposedBy: JsonParser.strOrNull(map, 'sessionProposedBy'),
      sessionConfirmedAt: JsonParser.dateOrNull(map, 'sessionConfirmedAt'),
      sessionStartedAt: JsonParser.dateOrNull(map, 'sessionStartedAt'),
      sessionCompletedAt: JsonParser.dateOrNull(map, 'sessionCompletedAt'),
      senderLastPingAt: JsonParser.dateOrNull(map, 'senderLastPingAt'),
      receiverLastPingAt: JsonParser.dateOrNull(map, 'receiverLastPingAt'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      updatedAt: JsonParser.dateOrNull(map, 'updatedAt'),
      lastActivityAt: JsonParser.dateOrNull(map, 'lastActivityAt'),
      learningPlan: LearningPlan.fromFirestore(map['learningPlan']),
      sessionRecap: JsonParser.strOrNull(map, 'sessionRecap'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'senderUid': senderUid,
        'receiverUid': receiverUid,
        'senderName': senderName,
        'receiverName': receiverName,
        'offeredSkillId': offeredSkillId,
        'offeredSkillName': offeredSkillName,
        'requestedSkillId': requestedSkillId,
        'requestedSkillName': requestedSkillName,
        'finalOfferedSkillId': finalOfferedSkillId ?? '',
        'finalOfferedSkillName': finalOfferedSkillName ?? '',
        'finalRequestedSkillId': finalRequestedSkillId ?? '',
        'finalRequestedSkillName': finalRequestedSkillName ?? '',
        'status': status.value,
        'isCompletedBySender': isCompletedBySender,
        'isCompletedByReceiver': isCompletedByReceiver,
        'senderConfirmed': senderConfirmed,
        'receiverConfirmed': receiverConfirmed,
        'ratedBySender': ratedBySender,
        'ratedByReceiver': ratedByReceiver,
        'sessionRoom': sessionRoom ?? '',
        'sessionLink': sessionLink ?? '',
        'sessionScheduledFor': sessionScheduledFor?.toIso8601String(),
        'sessionProposedBy': sessionProposedBy ?? '',
        'sessionConfirmedAt': sessionConfirmedAt?.toIso8601String(),
        'sessionStartedAt': sessionStartedAt?.toIso8601String(),
        'sessionCompletedAt': sessionCompletedAt?.toIso8601String(),
        'senderLastPingAt': senderLastPingAt?.toIso8601String(),
        'receiverLastPingAt': receiverLastPingAt?.toIso8601String(),
        // createdAt / updatedAt / lastActivityAt are intentionally NOT part of
        // this map: they are server-managed (FieldValue.serverTimestamp()).
        // Writing them here used to overwrite the stored Timestamp with an
        // ISO string — or with null, because a server Timestamp did not parse
        // back into a DateTime — which made the document drop out of every
        // `orderBy('createdAt')` query (accepted requests vanished from the
        // Requests tab).
      };
}
