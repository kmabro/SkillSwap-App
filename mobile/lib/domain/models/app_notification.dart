import '../enums.dart';
import '../json_parser.dart';

/// In-app notification (`notifications/{id}`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.uid,
    required this.message,
    required this.type,
    this.route,
    this.isRead = false,
    this.createdAt,
  });

  final String id;
  final String uid; // recipient
  final String message; // ≤255 chars (rule-enforced)
  final NotificationType type;
  final String? route; // in-app navigation target, e.g. '/requests'
  final bool isRead;
  final DateTime? createdAt;

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        uid: uid,
        message: message,
        type: type,
        route: route,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  factory AppNotification.fromFirestore(String id, Map<String, dynamic> map) {
    return AppNotification(
      id: id,
      uid: JsonParser.str(map, 'uid'),
      message: JsonParser.str(map, 'message'),
      type: NotificationType.fromValue(JsonParser.str(map, 'notifType', 'system')),
      route: JsonParser.strOrNull(map, 'route'),
      isRead: JsonParser.boolOf(map, 'isRead'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'uid': uid,
        'message': message,
        'notifType': type.value,
        'route': route ?? '',
        'isRead': isRead,
        'createdAt': createdAt?.toIso8601String(),
      };
}

/// Review (`reviews/{requestId}_{fromUid}` — deterministic id enforces the
/// one-review-per-rater-per-exchange rule at the database level).
class Review {
  const Review({
    required this.exchangeRequestId,
    required this.fromUid,
    required this.toUid,
    required this.rating,
    this.feedback = '',
    this.createdAt,
    this.fromUserName,
    this.sentimentFlag = false,
  });

  final String exchangeRequestId;
  final String fromUid;
  final String toUid;
  final int rating; // 1..5
  final String feedback;
  final DateTime? createdAt;
  final String? fromUserName;

  /// True when the AI tone screen flagged this feedback as harsh and the
  /// author chose to post it anyway (admin feedback queue shows a marker).
  final bool sentimentFlag;

  String get documentId => '${exchangeRequestId}_$fromUid';

  factory Review.fromFirestore(String id, Map<String, dynamic> map) {
    return Review(
      exchangeRequestId: JsonParser.str(map, 'exchangeRequestId'),
      fromUid: JsonParser.str(map, 'fromUid'),
      toUid: JsonParser.str(map, 'toUid'),
      rating: JsonParser.intOf(map, 'rating'),
      feedback: JsonParser.str(map, 'feedback'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      fromUserName: JsonParser.strOrNull(map, 'fromUserName'),
      sentimentFlag: JsonParser.boolOf(map, 'sentimentFlag'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'exchangeRequestId': exchangeRequestId,
        'fromUid': fromUid,
        'toUid': toUid,
        'rating': rating,
        'feedback': feedback,
        'createdAt': createdAt?.toIso8601String(),
        'fromUserName': fromUserName ?? '',
        'sentimentFlag': sentimentFlag,
      };
}
