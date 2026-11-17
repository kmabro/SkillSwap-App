import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/app_notification.dart';
import '../firebase/firebase_bootstrap.dart';

abstract class NotificationsRepository {
  Stream<List<AppNotification>> watchNotifications(String uid, {int limit = 40});
  Stream<int> watchUnreadCount(String uid);
  Future<void> markRead(String uid, String notificationId);
  Future<void> markAllRead(String uid);
  Future<void> deleteNotification(String notificationId);
  Future<void> clearAll(String uid);
}

class FirebaseNotificationsRepository implements NotificationsRepository {
  FirebaseNotificationsRepository(this._bootstrap);

  final FirebaseBootstrap _bootstrap;

  FirebaseFirestore get _db => _bootstrap.firestore;

  @override
  Stream<List<AppNotification>> watchNotifications(String uid,
      {int limit = 40}) {
    return _db
        .collection('notifications')
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AppNotification.fromFirestore(d.id, d.data()))
            .toList());
  }

  @override
  Stream<int> watchUnreadCount(String uid) {
    return _db
        .collection('notifications')
        .where('uid', isEqualTo: uid)
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snap) => snap.docs.length);
  }

  @override
  Future<void> markRead(String uid, String notificationId) async {
    await _db
        .collection('notifications')
        .doc(notificationId)
        .update({'isRead': true});
  }

  @override
  Future<void> markAllRead(String uid) async {
    final unread = await _db
        .collection('notifications')
        .where('uid', isEqualTo: uid)
        .where('isRead', isEqualTo: false)
        .get();
    final batch = _db.batch();
    for (final d in unread.docs) {
      batch.update(d.reference, {'isRead': true});
    }
    await batch.commit();
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    if (notificationId.isEmpty) return;
    await _db.collection('notifications').doc(notificationId).delete().catchError((_) {});
  }

  @override
  Future<void> clearAll(String uid) async {
    if (uid.isEmpty) return;
    final snap = await _db
        .collection('notifications')
        .where('uid', isEqualTo: uid)
        .get();
    final batch = _db.batch();
    for (final d in snap.docs) {
      batch.delete(d.reference);
    }
    await batch.commit().catchError((_) {});
  }
}
