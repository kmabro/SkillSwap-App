import '../enums.dart';
import '../json_parser.dart';

/// Chat message (`conversations/{conversationId}/messages/{msgId}`).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderUid,
    required this.receiverUid,
    required this.text,
    this.type = MessageType.user,
    this.attachmentUrl,
    this.attachmentType,
    this.attachmentName,
    this.createdAt,
    this.readAt,
    this.reactions = const {},
    this.deletedAt,
  });

  final String id;
  final String senderUid;
  final String receiverUid;
  final String text;
  final MessageType type;
  final String? attachmentUrl;
  final String? attachmentType; // image | video | audio | file
  final String? attachmentName;
  final DateTime? createdAt;
  final DateTime? readAt;

  /// Emoji → uids of the users who picked it (one reaction per user).
  final Map<String, List<String>> reactions;

  /// Soft-delete marker ("unsend"): the text was blanked server-side and the
  /// UI renders a placeholder instead of the content.
  final DateTime? deletedAt;

  bool get isSystem => type == MessageType.system;

  /// Unsent messages keep their doc (and attachments) but show a placeholder.
  bool get isDeleted => deletedAt != null;

  bool isMine(String uid) => senderUid == uid && !isSystem;

  bool get isRead => readAt != null;

  /// The emoji [uid] reacted with, or null (a user holds at most one).
  String? myReaction(String uid) {
    for (final entry in reactions.entries) {
      if (entry.value.contains(uid)) return entry.key;
    }
    return null;
  }

  /// Reactions map after [uid] toggles [emoji]: the uid is first removed from
  /// every list (so switching emoji moves it), then re-added under [emoji]
  /// unless [emoji] was already [uid]'s reaction (then it is a removal).
  /// Empty lists are dropped. Shared by the Firestore repository and fakes.
  Map<String, List<String>> reactionsAfterToggle(String uid, String emoji) {
    final updated = <String, List<String>>{
      for (final entry in reactions.entries) entry.key: List.of(entry.value),
    };
    final mine = myReaction(uid);
    for (final uids in updated.values) {
      uids.remove(uid);
    }
    if (mine != emoji) {
      updated.putIfAbsent(emoji, () => <String>[]).add(uid);
    }
    updated.removeWhere((_, uids) => uids.isEmpty);
    return updated;
  }

  /// Human-readable file name with extension.
  String get displayFileName {
    if (attachmentName != null && attachmentName!.trim().isNotEmpty) {
      return attachmentName!.trim();
    }
    if (attachmentUrl != null && attachmentUrl!.isNotEmpty) {
      try {
        final uri = Uri.tryParse(attachmentUrl!);
        if (uri != null && uri.pathSegments.isNotEmpty) {
          final lastSeg = uri.pathSegments.last;
          if (lastSeg.contains('.')) return lastSeg;
        }
      } catch (_) {}
    }
    if (attachmentType == 'image') return 'photo.png';
    if (attachmentType == 'video') return 'video.mp4';
    if (attachmentType == 'audio') return 'audio.mp3';
    return 'attachment.file';
  }

  /// Uppercase extension (e.g. PNG, PDF, JPG, DOCX).
  String get displayFileExtension {
    final name = displayFileName;
    final dot = name.lastIndexOf('.');
    if (dot != -1 && dot < name.length - 1) {
      return name.substring(dot + 1).toUpperCase();
    }
    return (attachmentType ?? 'FILE').toUpperCase();
  }

  factory ChatMessage.fromFirestore(String id, Map<String, dynamic> map) {
    return ChatMessage(
      id: id,
      senderUid: JsonParser.str(map, 'senderUid'),
      receiverUid: JsonParser.str(map, 'receiverUid'),
      text: JsonParser.str(map, 'text'),
      type: JsonParser.str(map, 'messageType', 'user') == 'system'
          ? MessageType.system
          : MessageType.user,
      attachmentUrl: JsonParser.strOrNull(map, 'attachmentUrl'),
      attachmentType: JsonParser.strOrNull(map, 'attachmentType'),
      attachmentName: JsonParser.strOrNull(map, 'attachmentName'),
      createdAt: JsonParser.dateOrNull(map, 'createdAt'),
      readAt: JsonParser.dateOrNull(map, 'readAt'),
      reactions: _reactionsOf(map),
      deletedAt: JsonParser.dateOrNull(map, 'deletedAt'),
    );
  }

  /// Tolerant reader for the `reactions` map: Firestore hands back
  /// `Map<dynamic, dynamic>`; anything malformed collapses to an empty map.
  static Map<String, List<String>> _reactionsOf(Map<String, dynamic> map) {
    final value = map['reactions'];
    if (value is! Map) return const {};
    final result = <String, List<String>>{};
    value.forEach((emoji, uids) {
      if (uids is List) {
        final list =
            uids.map((e) => e.toString()).where((u) => u.isNotEmpty).toList();
        if (list.isNotEmpty) result[emoji.toString()] = list;
      }
    });
    return result;
  }

  Map<String, dynamic> toFirestore() => {
        'senderUid': senderUid,
        'receiverUid': receiverUid,
        'text': text,
        'messageType': type == MessageType.system ? 'system' : 'user',
        'attachmentUrl': attachmentUrl ?? '',
        'attachmentType': attachmentType ?? '',
        if (attachmentName != null) 'attachmentName': attachmentName,
        'createdAt': createdAt?.toIso8601String(),
        'readAt': readAt?.toIso8601String(),
        'reactions': reactions,
        // Omitted while null so "the doc has deletedAt" == "message unsent"
        // (Firestore stores explicit nulls; rules rely on the key's absence).
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };
}

/// Conversation summary (`conversations/{uidA_uidB}`, sorted participant ids).
class Conversation {
  const Conversation({
    required this.id,
    required this.participantUids,
    this.lastMessagePreview = '',
    this.lastMessageSenderUid = '',
    this.lastMessageAt,
    this.unreadByA = 0,
    this.unreadByB = 0,
    this.typingA,
    this.typingB,
    this.archivedBy = const [],
    this.deletedBy = const [],
    this.markedUnreadBy = const [],
  });

  final String id;
  final List<String> participantUids; // sorted ascending
  final String lastMessagePreview;
  final String lastMessageSenderUid;
  final DateTime? lastMessageAt;
  final int unreadByA; // unread count for participantUids[0]
  final int unreadByB; // unread count for participantUids[1]
  final List<String> archivedBy;
  final List<String> deletedBy;
  final List<String> markedUnreadBy;

  bool isArchivedFor(String uid) => archivedBy.contains(uid);
  bool isDeletedFor(String uid) => deletedBy.contains(uid);
  bool isMarkedUnreadFor(String uid) => markedUnreadBy.contains(uid);

  /// Typing heartbeats (doc fields `typingA` / `typingB`). The participants
  /// array is sorted at creation, so the slot for a uid is deterministic and
  /// independent of who wrote the doc: `typingA` is the last heartbeat of
  /// `participantUids[0]`, `typingB` of `participantUids[1]`.
  final DateTime? typingA;
  final DateTime? typingB;

  /// A heartbeat is considered "typing" while it is younger than this window;
  /// the writer refreshes at least every 3 s (see ChatThreadScreen).
  static const typingWindow = Duration(seconds: 8);

  static String conversationIdFor(String uidA, String uidB) {
    final ids = [uidA, uidB]..sort();
    return ids.join('_');
  }

  int unreadFor(String uid) {
    if (participantUids.isEmpty) return 0;
    return uid == participantUids[0] ? unreadByA : unreadByB;
  }

  String otherUid(String myUid) =>
      participantUids.firstWhere((u) => u != myUid, orElse: () => myUid);

  /// Last typing heartbeat written by [uid], or null if [uid] is not a
  /// participant (or has no heartbeat).
  DateTime? typingAtFor(String uid) {
    if (participantUids.isEmpty) return null;
    if (uid == participantUids[0]) return typingA;
    if (participantUids.length > 1 && uid == participantUids[1]) {
      return typingB;
    }
    return null;
  }

  /// Whether the other party (from [myUid]'s perspective) has a heartbeat
  /// inside [typingWindow]. abs() tolerates device clocks that lag slightly
  /// behind Firestore server time.
  bool isOtherTyping(String myUid) {
    final at = typingAtFor(otherUid(myUid));
    if (at == null) return false;
    return DateTime.now().difference(at).abs() < typingWindow;
  }

  factory Conversation.fromFirestore(String id, Map<String, dynamic> map) {
    return Conversation(
      id: id,
      participantUids: JsonParser.strList(map, 'participants'),
      lastMessagePreview: JsonParser.str(map, 'lastMessagePreview'),
      lastMessageSenderUid: JsonParser.str(map, 'lastMessageSenderUid'),
      lastMessageAt: JsonParser.dateOrNull(map, 'lastMessageAt'),
      unreadByA: JsonParser.intOf(map, 'unreadByA'),
      unreadByB: JsonParser.intOf(map, 'unreadByB'),
      typingA: JsonParser.dateOrNull(map, 'typingA'),
      typingB: JsonParser.dateOrNull(map, 'typingB'),
      archivedBy: JsonParser.strList(map, 'archivedBy'),
      deletedBy: JsonParser.strList(map, 'deletedBy'),
      markedUnreadBy: JsonParser.strList(map, 'markedUnreadBy'),
    );
  }

  Map<String, dynamic> toFirestore() => {
        'participants': participantUids,
        'lastMessagePreview': lastMessagePreview,
        'lastMessageSenderUid': lastMessageSenderUid,
        'lastMessageAt': lastMessageAt?.toIso8601String(),
        'unreadByA': unreadByA,
        'unreadByB': unreadByB,
        'typingA': typingA?.toIso8601String(),
        'typingB': typingB?.toIso8601String(),
        'archivedBy': archivedBy,
        'deletedBy': deletedBy,
        'markedUnreadBy': markedUnreadBy,
      };
}
