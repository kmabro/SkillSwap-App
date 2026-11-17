import 'dart:async';
import 'dart:typed_data';

import 'package:skillswap_mobile/core/errors/failures.dart';
import 'package:skillswap_mobile/domain/models/app_notification.dart';
import 'package:skillswap_mobile/domain/models/chat_message.dart';
import 'package:skillswap_mobile/domain/models/user_profile.dart';
import 'package:skillswap_mobile/services/repositories/auth_repository.dart';
import 'package:skillswap_mobile/services/repositories/chat_repository.dart';
import 'package:skillswap_mobile/services/repositories/notifications_repository.dart';

/// In-memory auth fake for controller/widget tests — no Firebase involved.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    Map<String, String> accounts = const {},
    Set<String> verifiedEmails = const {},
    Set<String> blockedEmails = const {},
  })  : accounts = Map.of(accounts),
        verifiedEmails = Set.of(verifiedEmails),
        blockedEmails = Set.of(blockedEmails);

  final Map<String, String> accounts; // email(lower) → password
  final Set<String> verifiedEmails;
  final Set<String> blockedEmails;

  @override
  AppAuthUser? currentUser;
  String? lastVerificationEmail;
  String? lastPasswordResetEmail;
  int registerCalls = 0;
  int loginCalls = 0;
  String? failRegisterMessage;
  String? failLoginMessage;

  /// Usernames that register() should treat as already claimed.
  Set<String> takenUsernames = {};

  @override
  Future<bool?> isUsernameAvailable(String username) async {
    final normalized = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_.]{3,30}$').hasMatch(normalized)) return null;
    return !takenUsernames.contains(normalized);
  }

  @override
  Stream<AppAuthUser?> authStateChanges() => Stream.value(currentUser);

  @override
  Stream<AppAuthUser?> userChanges() => Stream.value(currentUser);

  @override
  bool get isConfigured => true;

  @override
  Future<AppAuthUser> register({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    if (failRegisterMessage != null) {
      throw AuthFailure(failRegisterMessage!);
    }
    final lower = email.toLowerCase();
    if (accounts.containsKey(lower)) {
      throw const AuthFailure('An account with this email already exists.');
    }
    accounts[lower] = password;
    currentUser =
        AppAuthUser(uid: 'uid_$username', email: lower, emailVerified: false);
    lastVerificationEmail = lower;
    return currentUser!;
  }

  @override
  Future<void> resendVerificationEmail() async {
    if (currentUser == null) {
      throw const AuthFailure('You are not signed in.');
    }
    lastVerificationEmail = currentUser!.email;
  }

  @override
  Future<AppAuthUser> reloadAndReturnUser() async => currentUser!;

  @override
  Future<AppAuthUser> login({
    required String identifier,
    required String password,
  }) async {
    loginCalls++;
    if (failLoginMessage != null) {
      throw AuthFailure(failLoginMessage!);
    }
    final email = identifier.contains('@')
        ? identifier.toLowerCase()
        : '$identifier@fake.dev';
    if (!accounts.containsKey(email) || accounts[email] != password) {
      throw const AuthFailure('Invalid credentials. Check and try again.');
    }
    if (blockedEmails.contains(email)) {
      throw const AuthFailure(
          'Your account has been blocked. Contact support.');
    }
    currentUser = AppAuthUser(
        uid: 'uid_$email',
        email: email,
        emailVerified: verifiedEmails.contains(email));
    return currentUser!;
  }

  @override
  Future<void> logout() async => currentUser = null;

  int googleCalls = 0;
  String? failGoogleMessage;

  @override
  Future<AppAuthUser> signInWithGoogle({bool allowNewUsers = true}) async {
    googleCalls++;
    if (failGoogleMessage != null) {
      throw AuthFailure(failGoogleMessage!);
    }
    const email = 'google.user@gmail.com';
    if (blockedEmails.contains(email)) {
      throw const AuthFailure(
          'Your account has been blocked. Contact support.');
    }
    if (!accounts.containsKey(email) && !allowNewUsers) {
      throw const AuthFailure('New registrations are currently closed.');
    }
    accounts.putIfAbsent(email, () => 'google');
    currentUser = const AppAuthUser(
        uid: 'uid_google', email: email, emailVerified: true);
    return currentUser!;
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    lastPasswordResetEmail = email.toLowerCase();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final email = currentUser?.email;
    if (email == null) {
      throw const AuthFailure('You are not signed in.');
    }
    if (accounts[email] != currentPassword) {
      throw const AuthFailure('Invalid credentials. Check and try again.');
    }
    accounts[email] = newPassword;
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    final email = currentUser?.email;
    if (email == null) {
      throw const AuthFailure('You are not signed in.');
    }
    if (accounts[email] != password) {
      throw const AuthFailure('Invalid credentials. Check and try again.');
    }
    accounts.remove(email);
    currentUser = null;
  }
}

/// In-memory chat fake: appended messages are echoed onto the message stream.
/// Serves a single optional [conversation] on [watchConversation] regardless
/// of the requested id (widget tests open exactly one thread).
class FakeChatRepository implements ChatRepository {
  FakeChatRepository({
    List<ChatMessage> initial = const [],
    Conversation? conversation,
  })  : _messages = List.of(initial),
        _conversation = conversation;

  final List<ChatMessage> _messages;
  final List<Map<String, Object?>> sentLog = [];
  final List<Map<String, String>> typingLog = [];
  int readCalls = 0;

  Conversation? _conversation;

  /// Current conversation state (updated by [setTyping]) for assertions.
  Conversation? get conversation => _conversation;

  void _emit() => _emitController?.add(List.unmodifiable(_messages));

  void _emitConversation() =>
      _conversationController?.add(_conversation);

  StreamController<List<ChatMessage>>? _emitController;
  StreamController<Conversation?>? _conversationController;

  @override
  Stream<List<Conversation>> watchConversations(String uid) =>
      Stream.value(const []);

  @override
  Future<Conversation?> conversationFor(String uidA, String uidB) async =>
      _conversation;

  @override
  Future<Conversation> ensureConversation(String uidA, String uidB) async {
    final participants = [uidA, uidB]..sort();
    return _conversation ??= Conversation(
      id: Conversation.conversationIdFor(uidA, uidB),
      participantUids: participants,
    );
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) {
    _conversationController ??=
        StreamController<Conversation?>.broadcast();
    Future.microtask(_emitConversation);
    return _conversationController!.stream;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String conversationId,
      {int limit = 40}) {
    _emitController ??=
        StreamController<List<ChatMessage>>.broadcast();
    Future.microtask(_emit);
    return _emitController!.stream;
  }

  @override
  Future<void> loadMoreMessages(String conversationId, int beforeCount,
      {int limit = 40}) async {}

  @override
  Future<ChatMessage> sendMessage({
    required String myUid,
    required String otherUid,
    String? text,
    Uint8List? attachmentBytes,
    String? attachmentName,
  }) async {
    if (myUid == otherUid) {
      throw Exception('You cannot message yourself.');
    }
    final message = ChatMessage(
      id: 'm${_messages.length + 1}',
      senderUid: myUid,
      receiverUid: otherUid,
      text: (text ?? '').trim(),
      createdAt: DateTime.now(),
    );
    _messages.add(message);
    sentLog.add({'from': myUid, 'to': otherUid, 'text': message.text});
    _emit();
    return message;
  }

  @override
  Future<void> markConversationRead(String conversationId, String myUid) async {
    readCalls++;
  }

  @override
  Future<void> markConversationUnread(String conversationId, String myUid) async {}

  @override
  Future<void> archiveConversation(String conversationId, String uid, {required bool archive}) async {}

  @override
  Future<void> deleteConversation(String conversationId, String uid) async {}

  @override
  Future<void> setTyping(String conversationId, String uid) async {
    typingLog.add({'conversationId': conversationId, 'uid': uid});
    final conv = _conversation;
    if (conv == null || conv.participantUids.isEmpty) return;
    final isSlotB = conv.participantUids.length > 1 &&
        uid == conv.participantUids[1];
    final now = DateTime.now();
    _conversation = Conversation(
      id: conv.id,
      participantUids: conv.participantUids,
      lastMessagePreview: conv.lastMessagePreview,
      lastMessageSenderUid: conv.lastMessageSenderUid,
      lastMessageAt: conv.lastMessageAt,
      unreadByA: conv.unreadByA,
      unreadByB: conv.unreadByB,
      typingA: isSlotB ? conv.typingA : now,
      typingB: isSlotB ? now : conv.typingB,
    );
    _emitConversation();
  }

  @override
  Future<void> toggleReaction(String conversationId, String messageId,
      String myUid, String emoji) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return;
    final message = _messages[index];
    if (message.isSystem || message.isDeleted) return;
    _messages[index] = _copyWith(
      message,
      reactions: message.reactionsAfterToggle(myUid, emoji),
    );
    _emit();
  }

  @override
  Future<void> unsendMessage(
      String conversationId, String messageId, String myUid) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return;
    final message = _messages[index];
    if (message.isSystem || message.senderUid != myUid) {
      throw const PermissionFailure(
          'Only the sender can unsend this message.');
    }
    // Mirrors the Firebase repository: content blanked, marker stamped,
    // attachments kept but hidden by the UI.
    _messages[index] = _copyWith(
      message,
      text: '',
      deletedAt: DateTime.now(),
    );
    _emit();
  }

  ChatMessage _copyWith(
    ChatMessage m, {
    String? text,
    Map<String, List<String>>? reactions,
    DateTime? deletedAt,
  }) =>
      ChatMessage(
        id: m.id,
        senderUid: m.senderUid,
        receiverUid: m.receiverUid,
        text: text ?? m.text,
        type: m.type,
        attachmentUrl: m.attachmentUrl,
        attachmentType: m.attachmentType,
        createdAt: m.createdAt,
        readAt: m.readAt,
        reactions: reactions ?? m.reactions,
        deletedAt: deletedAt ?? m.deletedAt,
      );

  void dispose() {
    _emitController?.close();
    _conversationController?.close();
  }
}

UserProfile fakeProfile(String uid, {String name = 'Test User'}) =>
    UserProfile(
      uid: uid,
      name: name,
      username: uid,
      email: '$uid@example.com',
      lastSeenAt: DateTime.now(),
    );

class FakeNotificationsRepository implements NotificationsRepository {
  FakeNotificationsRepository({List<AppNotification> initial = const []})
      : _items = List.of(initial);

  final List<AppNotification> _items;
  final StreamController<List<AppNotification>> _controller =
      StreamController<List<AppNotification>>.broadcast();

  void _emit() {
    _controller.add(List.unmodifiable(_items));
  }

  @override
  Stream<List<AppNotification>> watchNotifications(String uid, {int limit = 40}) {
    Future.microtask(_emit);
    return _controller.stream;
  }

  @override
  Stream<int> watchUnreadCount(String uid) {
    return _controller.stream.map((list) => list.where((n) => !n.isRead).length);
  }

  @override
  Future<void> markRead(String uid, String notificationId) async {
    final idx = _items.indexWhere((n) => n.id == notificationId);
    if (idx >= 0) {
      _items[idx] = _items[idx].copyWith(isRead: true);
      _emit();
    }
  }

  @override
  Future<void> markAllRead(String uid) async {
    for (int i = 0; i < _items.length; i++) {
      _items[i] = _items[i].copyWith(isRead: true);
    }
    _emit();
  }

  @override
  Future<void> deleteNotification(String notificationId) async {
    _items.removeWhere((n) => n.id == notificationId);
    _emit();
  }

  @override
  Future<void> clearAll(String uid) async {
    _items.clear();
    _emit();
  }

  void dispose() {
    _controller.close();
  }
}
