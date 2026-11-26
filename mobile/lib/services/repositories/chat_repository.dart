import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/errors/failures.dart';
import '../../domain/logic/attachment_util.dart';
import '../../domain/logic/validators.dart';
import '../../domain/models/chat_message.dart';
import '../cloudinary/cloudinary_client.dart';
import '../firebase/firebase_bootstrap.dart';

abstract class ChatRepository {
  Stream<List<Conversation>> watchConversations(String uid);
  Future<Conversation?> conversationFor(String uidA, String uidB);
  Future<Conversation> ensureConversation(String uidA, String uidB);

  /// Live conversation doc (typing heartbeats) for an open thread; null until
  /// the conversation exists.
  Stream<Conversation?> watchConversation(String conversationId);

  Stream<List<ChatMessage>> watchMessages(String conversationId,
      {int limit = 40});
  Future<void> loadMoreMessages(String conversationId, int beforeCount,
      {int limit = 40});

  Future<ChatMessage> sendMessage({
    required String myUid,
    required String otherUid,
    String? text,
    Uint8List? attachmentBytes,
    String? attachmentName,
  });

  Future<void> markConversationRead(String conversationId, String myUid);
  Future<void> markConversationUnread(String conversationId, String myUid);
  Future<void> archiveConversation(String conversationId, String uid, {required bool archive});
  Future<void> deleteConversation(String conversationId, String uid);

  /// Refreshes [uid]'s typing heartbeat on the conversation doc. The doc
  /// stores one timestamp per slot — `typingA` for participants[0] and
  /// `typingB` for participants[1] — because the participants array is
  /// sorted, so a uid's slot is deterministic regardless of who wrote the
  /// doc. Clients call this at most once every 3 s; readers treat a
  /// heartbeat older than [Conversation.typingWindow] (8 s) as "not typing".
  Future<void> setTyping(String conversationId, String uid);

  /// Toggles [myUid]'s reaction to [emoji] on a message. One reaction per
  /// user: the uid is removed from every emoji list first, then added to
  /// [emoji] unless it was already there (removal). System and unsent
  /// messages are ignored.
  Future<void> toggleReaction(String conversationId, String messageId,
      String myUid, String emoji);

  /// Soft-deletes ("unsends") a message: sets `deletedAt` and blanks the
  /// text server-side; attachments stay in storage but the UI hides them.
  /// Only the sender may unsend; otherwise throws [PermissionFailure].
  Future<void> unsendMessage(
      String conversationId, String messageId, String myUid);
}

class FirebaseChatRepository implements ChatRepository {
  FirebaseChatRepository(this._bootstrap, this._cloudinary);

  final FirebaseBootstrap _bootstrap;
  final CloudinaryClient _cloudinary;

  FirebaseFirestore get _db => _bootstrap.firestore;

  @override
  Stream<List<Conversation>> watchConversations(String uid) {
    if (uid.isEmpty) return Stream.value(const <Conversation>[]);
    return _db
        .collection('conversations')
        .where('participants', arrayContains: uid)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => Conversation.fromFirestore(d.id, d.data()))
          .toList();
      list.sort((a, b) {
        final aTime = a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });
      return list;
    }).handleError((_) => <Conversation>[]);
  }

  @override
  Future<Conversation?> conversationFor(String uidA, String uidB) async {
    if (uidA.isEmpty || uidB.isEmpty) return null;
    try {
      final id = Conversation.conversationIdFor(uidA, uidB);
      final doc = await _db.collection('conversations').doc(id).get();
      if (!doc.exists) return null;
      return Conversation.fromFirestore(doc.id, doc.data()!);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Conversation> ensureConversation(String uidA, String uidB) async {
    final conversationId = Conversation.conversationIdFor(uidA, uidB);
    final participants = [uidA, uidB]..sort();
    if (uidA.isEmpty || uidB.isEmpty) {
      return Conversation(
        id: conversationId,
        participantUids: participants,
      );
    }
    try {
      final convRef = _db.collection('conversations').doc(conversationId);
      final data = {
        'participants': participants,
        'createdAt': FieldValue.serverTimestamp(),
      };
      await convRef.set(data, SetOptions(merge: true));
      return Conversation(
        id: conversationId,
        participantUids: participants,
      );
    } catch (_) {
      return Conversation(
        id: conversationId,
        participantUids: participants,
      );
    }
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) async* {
    if (conversationId.isEmpty) {
      yield null;
      return;
    }
    yield null;
    try {
      final stream = _db
          .collection('conversations')
          .doc(conversationId)
          .snapshots();
      await for (final doc in stream) {
        yield doc.exists
            ? Conversation.fromFirestore(doc.id, doc.data()!)
            : null;
      }
    } catch (_) {
      yield null;
    }
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId,
      {int limit = 40}) async* {
    if (conversationId.isEmpty) {
      yield const <ChatMessage>[];
      return;
    }
    // Yield an empty list immediately so the UI is never stuck on a perpetual spinner
    yield const <ChatMessage>[];
    try {
      final stream = _db
          .collection('conversations')
          .doc(conversationId)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots();
      await for (final snap in stream) {
        final list = snap.docs
            .map((d) => ChatMessage.fromFirestore(d.id, d.data()))
            .toList();
        yield list.reversed.toList(); // oldest → newest for the thread UI
      }
    } catch (_) {
      yield const <ChatMessage>[];
    }
  }

  @override
  Future<void> loadMoreMessages(
      String conversationId, int beforeCount,
      {int limit = 40}) async {
    // Pagination is driven by the UI via watchMessages limit bumps (each
    // bump re-subscribes with a larger limit); no extra read is needed here.
    // Deliberately not a get(): that would charge beforeCount + limit reads
    // and discard the result.
  }

  /// Uploads to Cloudinary (unsigned preset) and returns the public URL plus
  /// a display kind (image/video/audio/file) for the message bubble.
  Future<({String url, String kind})> _uploadAttachment(
      String myUid, Uint8List bytes, String fileName) async {
    final result = await _cloudinary.uploadAttachment(
      bytes: bytes,
      fileName: fileName,
      uid: myUid,
    );
    final kind = switch (result.resourceType) {
      'image' => 'image',
      'video' => 'video',
      'audio' => 'audio',
      _ => AttachmentUtil.kindForExtension(
              AttachmentUtil.extensionOf(fileName) ?? '')
          .name,
    };
    return (url: result.url, kind: kind);
  }

  @override
  Future<ChatMessage> sendMessage({
    required String myUid,
    required String otherUid,
    String? text,
    Uint8List? attachmentBytes,
    String? attachmentName,
  }) async {
    if (myUid == otherUid) {
      throw const ValidationFailure('You cannot message yourself.');
    }
    final validationError =
        Validators.message(text, attachmentProvided: attachmentBytes != null);
    if (validationError != null) throw ValidationFailure(validationError);

    // Block guard (either direction) — both doc ids resolve in parallel.
    final blockDocs = await Future.wait([
      _db.collection('blocks').doc('${myUid}_$otherUid').get(),
      _db.collection('blocks').doc('${otherUid}_$myUid').get(),
    ]);
    if (blockDocs.any((d) => d.exists)) {
      throw const PermissionFailure(
          'Messaging is unavailable between these accounts.');
    }

    String? attachmentUrl;
    var attachmentType = '';
    if (attachmentBytes != null && attachmentName != null) {
      final uploaded =
          await _uploadAttachment(myUid, attachmentBytes, attachmentName);
      attachmentUrl = uploaded.url;
      attachmentType = uploaded.kind;
    }

    final conversationId = Conversation.conversationIdFor(myUid, otherUid);
    final convRef = _db.collection('conversations').doc(conversationId);
    final msgRef = convRef.collection('messages').doc();
    final trimmed = (text ?? '').trim();
    final String preview;
    if (trimmed.isNotEmpty) {
      if (attachmentUrl != null) {
        preview = '$trimmed (📎 ${attachmentName ?? 'Attachment'})';
      } else {
        preview =
            trimmed.length > 80 ? '${trimmed.substring(0, 80)}…' : trimmed;
      }
    } else if (attachmentUrl != null) {
      if (attachmentType == 'image') {
        preview = '📷 ${attachmentName ?? 'Photo'}';
      } else {
        preview = '📎 ${attachmentName ?? 'File'}';
      }
    } else {
      preview = 'Tap to start chatting';
    }

    final message = ChatMessage(
      id: msgRef.id,
      senderUid: myUid,
      receiverUid: otherUid,
      text: trimmed,
      attachmentUrl: attachmentUrl,
      attachmentType: attachmentType,
      attachmentName: attachmentName,
      createdAt: DateTime.now(),
    );

    try {
      await _db.runTransaction((tx) async {
        final convSnap = await tx.get(convRef);
        final participants = [myUid, otherUid]..sort();
        if (!convSnap.exists) {
          tx.set(convRef, {
            'participants': participants,
            'lastMessagePreview': preview,
            'lastMessageSenderUid': myUid,
            'lastMessageAt': FieldValue.serverTimestamp(),
            'unreadByA': participants[0] == myUid ? 0 : 1,
            'unreadByB': participants[1] == myUid ? 0 : 1,
          });
        } else {
          final data = convSnap.data()!;
          final unreadA = (data['unreadByA'] as num?)?.toInt() ?? 0;
          final unreadB = (data['unreadByB'] as num?)?.toInt() ?? 0;
          tx.update(convRef, {
            'lastMessagePreview': preview,
            'lastMessageSenderUid': myUid,
            'lastMessageAt': FieldValue.serverTimestamp(),
            'unreadByA': participants[0] == myUid ? unreadA : unreadA + 1,
            'unreadByB': participants[1] == myUid ? unreadB : unreadB + 1,
          });
        }
        tx.set(msgRef, {
          ...message.toFirestore(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
    } catch (_) {
      // Direct set fallback for web transactions or contention
      final participants = [myUid, otherUid]..sort();
      await convRef.set({
        'participants': participants,
        'lastMessagePreview': preview,
        'lastMessageSenderUid': myUid,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'unreadByA': participants[0] == myUid ? 0 : 1,
        'unreadByB': participants[1] == myUid ? 0 : 1,
      }, SetOptions(merge: true));
      await msgRef.set({
        ...message.toFirestore(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    return message;
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _unreadMessages(
          DocumentReference<Map<String, dynamic>> convRef, String myUid) =>
      convRef
          .collection('messages')
          .where('receiverUid', isEqualTo: myUid)
          .where('readAt', isNull: true)
          .get();

  @override
  Future<void> markConversationRead(String conversationId, String myUid) async {
    if (conversationId.isEmpty || myUid.isEmpty) return;
    try {
      final convRef = _db.collection('conversations').doc(conversationId);
      final results =
          await Future.wait([_unreadMessages(convRef, myUid), convRef.get()]);
      final unread = results[0] as QuerySnapshot<Map<String, dynamic>>;
      final convSnap = results[1] as DocumentSnapshot<Map<String, dynamic>>;
      final batch = _db.batch();
      var opCount = 0;
      for (final d in unread.docs) {
        batch.update(d.reference, {'readAt': FieldValue.serverTimestamp()});
        opCount++;
      }
      if (convSnap.exists) {
        final data = convSnap.data()!;
        final participants = (data['participants'] as List? ?? [])
            .map((e) => e.toString())
            .toList();
        if (participants.isNotEmpty) {
          final update = <String, dynamic>{};
          if (participants[0] == myUid && (data['unreadByA'] as num?) != 0) {
            update['unreadByA'] = 0;
          }
          if (participants.length > 1 &&
              participants[1] == myUid &&
              (data['unreadByB'] as num?) != 0) {
            update['unreadByB'] = 0;
          }
          if (data['markedUnreadBy'] is List &&
              (data['markedUnreadBy'] as List).contains(myUid)) {
            update['markedUnreadBy'] = FieldValue.arrayRemove([myUid]);
          }
          if (update.isNotEmpty) {
            batch.update(convRef, update);
            opCount++;
          }
        }
      }
      if (opCount > 0) {
        await batch.commit();
      }
    } catch (_) {
      // Guard against Firestore empty batch write or permission errors on background sync
    }
  }

  @override
  Future<void> markConversationUnread(String conversationId, String myUid) async {
    if (conversationId.isEmpty || myUid.isEmpty) return;
    try {
      final convRef = _db.collection('conversations').doc(conversationId);
      final snap = await convRef.get();
      if (!snap.exists) return;
      final data = snap.data();
      final participants = (data?['participants'] as List? ?? [])
          .map((e) => e.toString())
          .toList();
      if (participants.isEmpty) return;
      final updateKey = participants[0] == myUid ? 'unreadByA' : 'unreadByB';
      await convRef.update({
        'markedUnreadBy': FieldValue.arrayUnion([myUid]),
        updateKey: FieldValue.increment(1),
      });
    } catch (_) {}
  }

  @override
  Future<void> archiveConversation(
      String conversationId, String uid, {required bool archive}) async {
    if (conversationId.isEmpty || uid.isEmpty) return;
    try {
      final convRef = _db.collection('conversations').doc(conversationId);
      await convRef.update({
        'archivedBy': archive
            ? FieldValue.arrayUnion([uid])
            : FieldValue.arrayRemove([uid]),
      });
    } catch (_) {}
  }

  @override
  Future<void> deleteConversation(String conversationId, String uid) async {
    if (conversationId.isEmpty || uid.isEmpty) return;
    try {
      final convRef = _db.collection('conversations').doc(conversationId);
      await convRef.update({
        'deletedBy': FieldValue.arrayUnion([uid]),
      });
    } catch (_) {}
  }

  /// Doc slot for [uid]'s typing heartbeat — `typingA` for participants[0],
  /// `typingB` for participants[1]; null when [uid] is not a participant.
  /// The participants array is sorted, so the slot is deterministic.
  static String? _typingSlotFor(Map<String, dynamic>? data, String uid) {
    final participants =
        (data?['participants'] as List? ?? []).map((e) => e.toString()).toList();
    if (participants.isEmpty) return null;
    if (uid == participants[0]) return 'typingA';
    if (participants.length > 1 && uid == participants[1]) return 'typingB';
    return null;
  }

  @override
  Future<void> setTyping(String conversationId, String uid) async {
    final convRef = _db.collection('conversations').doc(conversationId);
    final snap = await convRef.get();
    if (!snap.exists) return; // nothing to heartbeat on yet
    final slot = _typingSlotFor(snap.data(), uid);
    if (slot == null) return;
    await convRef
        .set({slot: FieldValue.serverTimestamp()}, SetOptions(merge: true));
  }

  @override
  Future<void> toggleReaction(String conversationId, String messageId,
      String myUid, String emoji) async {
    final msgRef = _db
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .doc(messageId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(msgRef);
      if (!snap.exists) return;
      final message = ChatMessage.fromFirestore(snap.id, snap.data()!);
      // System and unsent messages carry no reactions.
      if (message.isSystem || message.isDeleted) return;
      tx.update(msgRef,
          {'reactions': message.reactionsAfterToggle(myUid, emoji)});
    });
  }

  @override
  Future<void> unsendMessage(
      String conversationId, String messageId, String myUid) async {
    final msgRef = _db
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .doc(messageId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(msgRef);
      if (!snap.exists) return;
      final data = snap.data()!;
      final isSystem = data['messageType']?.toString() == 'system';
      final senderUid = data['senderUid']?.toString() ?? '';
      if (isSystem || senderUid != myUid) {
        throw const PermissionFailure(
            'Only the sender can unsend this message.');
      }
      // Soft delete: content is removed server-side; attachments are kept in
      // storage but hidden by the UI via the deletedAt marker.
      tx.update(msgRef, {
        'deletedAt': FieldValue.serverTimestamp(),
        'text': '',
      });
    });
  }
}
