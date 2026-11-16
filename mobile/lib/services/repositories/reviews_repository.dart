import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/failures.dart';
import '../../domain/enums.dart';
import '../../domain/logic/validators.dart';
import '../../domain/models/app_notification.dart';
import '../../domain/models/exchange_request.dart';
import '../firebase/firebase_bootstrap.dart';
import '../push/push_relay.dart';
import 'settings_repository.dart';

abstract class ReviewsRepository {
  Stream<List<Review>> watchReviewsForUser(String uid, {int limit = 20});
  Future<Review?> myReviewForRequest(String requestId, String myUid);

  /// Submit a review for a completed exchange. All web-parity eligibility
  /// rules are re-checked inside the transaction.
  Future<Review> submitReview({
    required String requestId,
    required String myUid,
    required int rating,
    String feedback = '',
    bool sentimentFlag = false,
  });
}

class FirebaseReviewsRepository implements ReviewsRepository {
  FirebaseReviewsRepository(this._bootstrap, this._settings);

  final FirebaseBootstrap _bootstrap;
  final SettingsRepository _settings;

  FirebaseFirestore get _db => _bootstrap.firestore;

  @override
  Stream<List<Review>> watchReviewsForUser(String uid, {int limit = 20}) {
    return _db
        .collection('reviews')
        .where('toUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => Review.fromFirestore(d.id, d.data())).toList());
  }

  @override
  Future<Review?> myReviewForRequest(String requestId, String myUid) async {
    final doc =
        await _db.collection('reviews').doc('${requestId}_$myUid').get();
    if (!doc.exists) return null;
    return Review.fromFirestore(doc.id, doc.data()!);
  }

  @override
  Future<Review> submitReview({
    required String requestId,
    required String myUid,
    required int rating,
    String feedback = '',
    bool sentimentFlag = false,
  }) async {
    if (Validators.rating(rating) == null) {
      throw const ValidationFailure('Rating must be between 1 and 5 stars.');
    }
    final settings = await _settings.current();
    if (!settings.allowRatingAfterSession) {
      throw const PermissionFailure(
          'Ratings are currently disabled by the administrator.');
    }
    final feedbackError = Validators.feedback(feedback,
        required: settings.requireFeedbackSubmission);
    if (feedbackError != null) throw ValidationFailure(feedbackError);

    final requestRef = _db.collection('exchangeRequests').doc(requestId);
    final reviewId = '${requestId}_$myUid';
    final reviewRef = _db.collection('reviews').doc(reviewId);

    return _db.runTransaction((tx) async {
      final requestSnap = await tx.get(requestRef);
      if (!requestSnap.exists) {
        throw const NotFoundFailure('Exchange request not found.');
      }
      final request = ExchangeRequest.fromFirestore(requestSnap.id,
          requestSnap.data()!);
      final isSender = request.senderUid == myUid;
      final isReceiver = request.receiverUid == myUid;
      if (!isSender && !isReceiver) {
        throw const PermissionFailure(
            'Only exchange participants can leave a review.');
      }
      if (request.status != RequestStatus.completed) {
        throw const PermissionFailure(
            'You can only review completed exchanges.');
      }
      if ((isSender && request.ratedBySender) ||
          (isReceiver && request.ratedByReceiver)) {
        throw const ConflictFailure('You already reviewed this exchange.');
      }
      final existing = await tx.get(reviewRef);
      if (existing.exists) {
        throw const ConflictFailure('You already reviewed this exchange.');
      }

      final toUid = isSender ? request.receiverUid : request.senderUid;
      final meDoc = await tx.get(_db.collection('users').doc(myUid));
      final myName = (meDoc.data()?['name'] as String?) ?? '';

      final review = Review(
        exchangeRequestId: requestId,
        fromUid: myUid,
        toUid: toUid,
        rating: rating,
        sentimentFlag: sentimentFlag,
        feedback: feedback.trim(),
        createdAt: DateTime.now(),
        fromUserName: myName,
      );
      tx.set(reviewRef, {
        ...review.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      tx.update(requestRef, {
        if (isSender) ...{
          'ratedBySender': true,
          'sender_rated': true, // legacy-compatible field names
        } else ...{
          'ratedByReceiver': true,
          'receiver_rated': true,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // Maintain the denormalized aggregate on the reviewed user.
      tx.update(_db.collection('users').doc(toUid), {
        'ratingSum': FieldValue.increment(rating),
        'ratingCount': FieldValue.increment(1),
      });

      tx.set(_db.collection('notifications').doc(), {
        'uid': toUid,
        'message': '$myName left you a $rating-star review!',
        'notifType': 'rating',
        'route': '/users/$myUid',
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Push delivery (fire-and-forget; a tx retry may re-send — harmless).
      PushRelay.send(
        toUid: toUid,
        body: '$myName left you a $rating-star review!',
        route: '/users/$myUid',
      );
      return review;
    });
  }
}
