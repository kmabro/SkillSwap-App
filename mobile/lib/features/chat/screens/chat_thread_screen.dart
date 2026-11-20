import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_downloader.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/user_widgets.dart';
import '../../../domain/logic/trust_metrics.dart';
import '../../../domain/models/chat_message.dart';
import '../../../domain/models/exchange_request.dart';
import '../../../services/ai/ai_service.dart';
import '../../../services/offline/offline_queue.dart';
import '../../../services/repository_providers.dart';
import '../widgets/smart_replies_bar.dart';
import 'inbox_screen.dart' show userProfileProvider;

class ChatThreadScreen extends ConsumerStatefulWidget {
  const ChatThreadScreen({super.key, required this.otherUid});

  final String otherUid;

  @override
  ConsumerState<ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends ConsumerState<ChatThreadScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _sending = false;
  bool _searching = false;
  String _searchQuery = '';
  String? _markedReadFor;
  bool _hasInitiallyScrolled = false;
  int _prevMessageCount = 0;
  int? _firstUnreadIndex;

  /// Last typing heartbeat sent to Firestore (throttle: one per 3 s).
  DateTime? _lastTypingPing;

  /// Rebuilds the header once per second while the peer is typing — the
  /// conversation doc only re-emits on writes, so without this the
  /// "typing…" label would stick until the next doc change.
  Timer? _typingDecayTimer;

  static final _conversationLimitProvider =
      StateProvider<int>((ref) => 40);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final myUid = ref.read(currentUidProvider);
        if (myUid != null && myUid.isNotEmpty && widget.otherUid.isNotEmpty) {
          ref
              .read(chatRepositoryProvider)
              .ensureConversation(myUid, widget.otherUid)
              .catchError((_) => Conversation(
                    id: Conversation.conversationIdFor(myUid, widget.otherUid),
                    participantUids: [myUid, widget.otherUid]..sort(),
                  ));
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _typingDecayTimer?.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleAutoScroll(List<ChatMessage> list, String myUid) {
    if (list.isEmpty) return;

    if (!_hasInitiallyScrolled) {
      _hasInitiallyScrolled = true;
      _prevMessageCount = list.length;

      // Find the first unread message from peer
      final unreadIdx = list.indexWhere(
        (m) => m.senderUid != myUid && m.readAt == null,
      );
      if (unreadIdx != -1) {
        _firstUnreadIndex = unreadIdx;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        final maxScroll = _scrollController.position.maxScrollExtent;
        if (unreadIdx != -1 && list.length > 1 && maxScroll > 0) {
          final fraction = (unreadIdx / list.length).clamp(0.0, 1.0);
          final target = (maxScroll * fraction).clamp(0.0, maxScroll);
          _scrollController.jumpTo(target);
        } else if (maxScroll > 0) {
          _scrollController.jumpTo(maxScroll);
        }
      });
      return;
    }

    if (list.length > _prevMessageCount) {
      _prevMessageCount = list.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scrollController.hasClients) return;
        final distanceToBottom =
            _scrollController.position.maxScrollExtent - _scrollController.offset;
        final lastMsg = list.last;
        if (lastMsg.senderUid == myUid || distanceToBottom < 350) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  /// Typing heartbeat on text changes, at most once every 3 s — the reader
  /// considers a heartbeat fresh for 8 s (Conversation.typingWindow), so a
  /// 3 s cadence keeps the indicator alive without flooding the doc.
  void _onComposerChanged(String text) {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null || myUid.isEmpty || text.trim().isEmpty) return;
    final now = DateTime.now();
    final last = _lastTypingPing;
    if (last != null && now.difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _lastTypingPing = now;
    ref
        .read(chatRepositoryProvider)
        .setTyping(Conversation.conversationIdFor(myUid, widget.otherUid), myUid)
        .ignore();
  }

  /// Starts/stops the 1 s decay poll depending on whether the label shows.
  void _maintainTypingDecayTimer(bool otherTyping) {
    if (otherTyping && _typingDecayTimer == null) {
      _typingDecayTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!otherTyping && _typingDecayTimer != null) {
      _typingDecayTimer?.cancel();
      _typingDecayTimer = null;
    }
  }

  Future<void> _send({Uint8List? attachmentBytes, String? attachmentName}) async {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null) return;
    if (_sending) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() => _sending = true);
    try {
      await ref.read(chatRepositoryProvider).sendMessage(
            myUid: myUid,
            otherUid: widget.otherUid,
            text: _controller.text,
            attachmentBytes: attachmentBytes,
            attachmentName: attachmentName,
          );
      _controller.clear();
    } catch (e) {
      // A Firestore transaction cannot be queued by the SDK, so an offline
      // send fails outright. Keep text messages (no attachment) in the durable
      // queue instead of losing what the user typed.
      if (isOfflineError(e) && attachmentBytes == null) {
        final text = _controller.text.trim();
        if (text.isNotEmpty) {
          await OfflineQueue.add('chat_message', {
            'uid': myUid,
            'otherUid': widget.otherUid,
            'text': text,
          });
          _controller.clear();
        }
        if (mounted) {
          showAppMessage(context,
              'You are offline — message queued and it will send automatically.');
        }
      } else if (mounted) {
        showAppError(context, e);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAttachment() async {
    final result = await FilePicker.platform.pickFiles();
    if (result == null) return;
    final file = result.files.single;
    Uint8List? bytes;
    if (file.bytes != null) {
      bytes = file.bytes;
    } else if (!kIsWeb && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return;
    await _send(attachmentBytes: bytes, attachmentName: file.name);
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider) ?? '';
    if (widget.otherUid.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat')),
        body: const Center(child: Text('Invalid chat partner')),
      );
    }
    final other = ref.watch(userProfileProvider(widget.otherUid));
    final conversationId =
        Conversation.conversationIdFor(myUid, widget.otherUid);
    final limit = ref.watch(_conversationLimitProvider);
    final messages =
        ref.watch(messagesProvider((conversationId, limit)));
    final conversation =
        ref.watch(threadConversationProvider(conversationId)).value;
    final otherTyping =
        myUid.isNotEmpty && (conversation?.isOtherTyping(myUid) ?? false);
    _maintainTypingDecayTimer(otherTyping);

    final activeReqs = ref.watch(activeRequestsProvider).value ?? const [];
    ExchangeRequest? activeExchange;
    for (final req in activeReqs) {
      if ((req.senderUid == myUid && req.receiverUid == widget.otherUid) ||
          (req.senderUid == widget.otherUid && req.receiverUid == myUid)) {
        activeExchange = req;
        break;
      }
    }

    // Mark read on open — once per conversation, not on every rebuild
    // (typing indicators and skeletons would otherwise re-fire it).
    if (myUid.isNotEmpty && _markedReadFor != conversationId) {
      _markedReadFor = conversationId;
      Future.microtask(() async {
        try {
          await ref
              .read(chatRepositoryProvider)
              .markConversationRead(conversationId, myUid);
        } catch (_) {}
      });
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.search_off : Icons.search),
            tooltip: 'Search in conversation',
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _searchQuery = '';
            }),
          ),
        ],
        title: other.when(
          loading: () => const Text('Chat'),
          error: (_, __) => const Text('Chat'),
          data: (user) {
            final isOnline = user?.lastSeenAt != null &&
                DateTime.now().difference(user!.lastSeenAt!).abs().inMinutes < 5;
            return InkWell(
              onTap: () => context.push('/profile/${widget.otherUid}'),
              borderRadius: BorderRadius.circular(10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      UserAvatar(profile: user, radius: 18),
                      if (isOnline)
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Theme.of(context).colorScheme.surface,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.username.isNotEmpty == true
                              ? '@${user!.username}'
                              : (user?.name ?? 'User'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        if (otherTyping)
                          Text('typing…',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ))
                        else
                          Text(
                            Presence.label(user?.lastSeenAt, DateTime.now()),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  isOnline ? FontWeight.w600 : FontWeight.w400,
                              color: isOnline
                                  ? const Color(0xFF10B981)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      body: Column(
        children: [
          if (activeExchange != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.primaryColor.withValues(alpha: 0.08),
              child: Row(
                children: [
                  const Icon(Icons.swap_horiz_rounded,
                      size: 18, color: AppTheme.primaryColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Swap: ${activeExchange.effectiveOfferedSkillName} ⇄ ${activeExchange.effectiveRequestedSkillName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () =>
                        context.push('/requests/${activeExchange!.id}'),
                    child: const Text('View', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: const InputDecoration(
                  hintText: 'Search this conversation…',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
          Expanded(
            child: messages.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
              error: (_, __) => const EmptyState(
                icon: Icons.forum_outlined,
                title: 'Say hello!',
                message: 'Messages are private between you two.',
              ),
              data: (allMessages) {
                final query = _searchQuery.trim().toLowerCase();
                final list = query.isEmpty
                    ? allMessages
                    : allMessages
                        .where((m) =>
                            m.text.toLowerCase().contains(query))
                        .toList();
                if (list.isEmpty) {
                  return query.isEmpty
                      ? const EmptyState(
                          icon: Icons.forum_outlined,
                          title: 'Say hello!',
                          message: 'Messages are private between you two.',
                        )
                      : const EmptyState(
                          icon: Icons.search_off,
                          title: 'No matches',
                          message: 'Try a different word.',
                        );
                }
                _handleAutoScroll(list, myUid);
                return ListView.builder(
                  controller: _scrollController,
                  reverse: false,
                  addAutomaticKeepAlives: false,
                  itemCount: list.length + (otherTyping ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == list.length) {
                      return const _TypingBubble();
                    }
                    final message = list[i];
                    final showDivider = i == 0 ||
                        !_isSameDay(message.createdAt, list[i - 1].createdAt);
                    final isFirstUnread =
                        _firstUnreadIndex != null && i == _firstUnreadIndex;
                    final bubble = _MessageBubble(message: message, myUid: myUid);
                    final unreadBanner = isFirstUnread
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: 0.25)),
                                ),
                                child: const Text(
                                  'Unread messages below',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : null;

                    if (!showDivider && !isFirstUnread) {
                      return bubble;
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDivider)
                          _DateDivider(date: message.createdAt ?? DateTime.now()),
                        if (unreadBanner != null) unreadBanner,
                        bubble,
                      ],
                    );
                  },
                );
              },
            ),
          ),
          SmartRepliesBar(
            conversationId: conversationId,
            myUid: myUid,
            otherUid: widget.otherUid,
            messages: messages.value ?? const [],
            onPick: (reply) {
              _controller.text = reply;
              _controller.selection = TextSelection.fromPosition(
                  TextPosition(offset: reply.length));
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.attach_file_rounded, color: AppTheme.primaryColor),
                      tooltip: 'Attach file',
                      onPressed: _sending ? null : _pickAttachment,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      child: TextField(
                        controller: _controller,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onChanged: _onComposerChanged,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Message…',
                          isDense: true,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: AppGradients.brand,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send, color: Colors.white, size: 20),
                      onPressed: _sending ? null : () => _send(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Emoji choices offered by the long-press reaction sheet.
const _reactionEmojis = ['👍', '❤️', '😂', '😮', '✨'];

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({required this.message, required this.myUid});

  final ChatMessage message;
  final String myUid;

  String get _conversationId =>
      Conversation.conversationIdFor(message.senderUid, message.receiverUid);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (message.isSystem) {
      return Align(
        alignment: Alignment.center,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 40),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.blueGrey.shade100,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            message.text.replaceFirst(RegExp(r'^\[SYSTEM\]\s*'), ''),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12, color: Colors.blueGrey.shade800, fontStyle: FontStyle.italic),
          ),
        ),
      );
    }

    // Unsent: small centered italic placeholder — no text, attachment or
    // timestamp is shown, and no actions are offered.
    if (message.isDeleted) {
      return Align(
        alignment: Alignment.center,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 40),
          child: Text(
            'Message unsent',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontStyle: FontStyle.italic,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final mine = message.senderUid == myUid;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = mine ? null : (isDark ? const Color(0xFF261C38) : const Color(0xFFF3EEFA));
    final bubbleBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.05);
    final visibleReactions = message.reactions.entries
        .where((entry) => entry.value.isNotEmpty)
        .toList();
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onLongPress: () => _showActions(context, ref),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3.5, horizontal: 12),
              padding:
                  const EdgeInsets.symmetric(vertical: 9, horizontal: 14),
              constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.74),
              decoration: BoxDecoration(
                gradient: mine ? AppGradients.brand : null,
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(mine ? 18 : 4),
                  bottomRight: Radius.circular(mine ? 4 : 18),
                ),
                border: mine ? null : Border.all(color: bubbleBorder),
                boxShadow: [
                  BoxShadow(
                    color: mine
                        ? AppTheme.primaryColor.withValues(alpha: 0.22)
                        : Colors.black.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment:
                    mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  if (message.text.isNotEmpty)
                    Text(
                      message.text,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.35,
                        color: mine
                            ? Colors.white
                            : (isDark ? AppTheme.darkText : AppTheme.textColor),
                      ),
                    ),
                  if (message.attachmentUrl != null &&
                      message.attachmentUrl!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    if (message.attachmentType == 'image')
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: () => _openAttachment(
                                context, message.attachmentUrl!,
                                fileName: message.displayFileName,
                                isImage: true),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxHeight: 220),
                                child: Image.network(
                                  message.attachmentUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.broken_image_rounded,
                                          size: 36),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(
                                  alpha: mine ? 0.20 : 0.06),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.image_outlined,
                                  size: 15,
                                  color: mine
                                      ? Colors.white
                                      : AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    message.displayFileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mine
                                          ? Colors.white
                                          : (isDark
                                              ? Colors.white
                                              : Colors.black87),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => _downloadFile(
                                      context,
                                      message.attachmentUrl!,
                                      message.displayFileName),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      Icons.download_rounded,
                                      size: 18,
                                      color: mine
                                          ? Colors.white
                                          : AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color:
                              Colors.black.withValues(alpha: mine ? 0.20 : 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.black
                                .withValues(alpha: mine ? 0.12 : 0.08),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: (mine
                                        ? Colors.white
                                        : AppTheme.primaryColor)
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                _iconForExtension(message.displayFileExtension),
                                size: 20,
                                color:
                                    mine ? Colors.white : AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${message.displayFileName} · Open attachment (${message.attachmentType ?? 'file'})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mine
                                          ? Colors.white
                                          : (isDark
                                              ? Colors.white
                                              : Colors.black87),
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Open attachment (${message.attachmentType ?? 'file'})',
                                    style: TextStyle(
                                      color: mine
                                          ? Colors.white70
                                          : Colors.black54,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.download_rounded, size: 20),
                              tooltip: 'Download file',
                              color: mine ? Colors.white : AppTheme.primaryColor,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _downloadFile(
                                  context,
                                  message.attachmentUrl!,
                                  message.displayFileName),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _time(message.createdAt),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: mine
                              ? Colors.white70
                              : (isDark ? Colors.white54 : Colors.black45),
                        ),
                      ),
                      if (mine) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.done_all_rounded,
                          size: 14.5,
                          color: message.isRead
                              ? const Color(0xFF34B7F1) // WhatsApp blue ticks
                              : Colors.white60,        // Grey sent ticks
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (visibleReactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
                children: [
                  for (final entry in visibleReactions)
                    _ReactionChip(
                      emoji: entry.key,
                      count: entry.value.length,
                      highlighted: entry.value.contains(myUid),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Long-press sheet: emoji reactions (plus remove when I have one) and,
  /// for my own messages, unsend.
  Future<void> _showActions(BuildContext context, WidgetRef ref) {
    final mine = message.senderUid == myUid;
    final myReaction = message.myReaction(myUid);
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final emoji in _reactionEmojis)
                    IconButton(
                      iconSize: 28,
                      tooltip: 'React $emoji',
                      onPressed: () => _react(sheetContext, ref, emoji),
                      icon: Text(emoji,
                          style: const TextStyle(fontSize: 24)),
                    ),
                ],
              ),
            ),
            if (myReaction != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.heart_broken_outlined),
                title: Text('Remove reaction ($myReaction)'),
                onTap: () => _react(sheetContext, ref, myReaction),
              ),
            if (mine)
              ListTile(
                dense: true,
                leading: Icon(Icons.undo_outlined,
                    color: Theme.of(sheetContext).colorScheme.error),
                title: const Text('Unsend'),
                onTap: () => _unsend(sheetContext, ref, context),
              ),
            if (!message.isSystem && message.text.trim().isNotEmpty)
              ListTile(
                dense: true,
                leading: const Icon(Icons.translate),
                title: const Text('Translate'),
                onTap: () => _translate(sheetContext, ref, context),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// AI translation of the message, shown in a dialog. Targets the device
  /// language; fails soft with the usual error surfaces.
  Future<void> _translate(
      BuildContext sheetContext, WidgetRef ref, BuildContext bubbleContext) async {
    Haptics.light();
    final locale =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    const languageNames = {
      'en': 'English', 'ur': 'Urdu', 'hi': 'Hindi', 'es': 'Spanish',
      'fr': 'French', 'de': 'German', 'ar': 'Arabic', 'zh': 'Chinese',
      'tr': 'Turkish', 'id': 'Indonesian', 'pt': 'Portuguese', 'ru': 'Russian',
    };
    final target = languageNames[locale] ?? 'English';
    Navigator.of(sheetContext).pop();
    if (!bubbleContext.mounted) return;
    // Show a loading dialog whose context we own for the whole flow.
    BuildContext? loadingContext;
    unawaited(showDialog<void>(
      context: bubbleContext,
      builder: (dialogCtx) {
        loadingContext = dialogCtx;
        return AlertDialog(
        title: Text('Translate to $target'),
        content: SizedBox(
          height: 72,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(strokeWidth: 2),
                const SizedBox(height: 12),
                Text('Translating…',
                    style: TextStyle(
                        fontSize: 12.5, color: Colors.grey.shade600)),
              ],
            ),
          ),
        ),
      );
      },
    ));
    String? translated;
    Object? failure;
    try {
      translated =
          await ref.read(aiServiceProvider).translate(message.text, target);
    } on AiException catch (e) {
      failure = e;
    } catch (e) {
      failure = e;
    }
    final loadingCtx = loadingContext;
    if (loadingCtx != null && loadingCtx.mounted) {
      Navigator.of(loadingCtx).pop();
    }
    if (!bubbleContext.mounted) return;
    final result = translated;
    if (result != null) {
      unawaited(showDialog<void>(
        context: bubbleContext,
        builder: (resultContext) => AlertDialog(
          title: Text('$target translation'),
          content: Text(result,
              style: const TextStyle(fontSize: 15, height: 1.45)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(resultContext),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: result));
                Navigator.pop(resultContext);
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copy'),
            ),
          ],
        ),
      ));
    } else if (failure != null) {
      showAppError(bubbleContext, failure);
    }
  }

  void _react(BuildContext sheetContext, WidgetRef ref, String emoji) {
    Navigator.of(sheetContext).pop();
    Haptics.selection();
    ref
        .read(chatRepositoryProvider)
        .toggleReaction(_conversationId, message.id, myUid, emoji)
        .ignore(); // optimistic: the stream re-renders the chip
  }

  Future<void> _unsend(
      BuildContext sheetContext, WidgetRef ref, BuildContext bubbleContext) {
    Navigator.of(sheetContext).pop();
    Haptics.light();
    return ref
        .read(chatRepositoryProvider)
        .unsendMessage(_conversationId, message.id, myUid)
        .catchError((Object e) {
      if (bubbleContext.mounted) showAppError(bubbleContext, e);
    });
  }

  String _time(DateTime? t) {
    if (t == null) return '';
    final local = t.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _downloadFile(
      BuildContext context, String url, String fileName) async {
    showAppMessage(context, 'Downloading $fileName…');
    try {
      await FileDownloader.downloadFile(url: url, fileName: fileName);
      if (context.mounted) {
        showAppMessage(context, 'Downloaded $fileName successfully');
      }
    } catch (e) {
      if (context.mounted) {
        showAppError(context, 'Failed to download $fileName: $e');
      }
    }
  }

  IconData _iconForExtension(String ext) {
    switch (ext.toUpperCase()) {
      case 'PDF':
        return Icons.picture_as_pdf_rounded;
      case 'PNG':
      case 'JPG':
      case 'JPEG':
      case 'WEBP':
      case 'GIF':
      case 'SVG':
        return Icons.image_rounded;
      case 'ZIP':
      case 'RAR':
      case '7Z':
      case 'TAR':
        return Icons.folder_zip_rounded;
      case 'MP4':
      case 'MOV':
      case 'AVI':
        return Icons.video_file_rounded;
      case 'MP3':
      case 'WAV':
      case 'AAC':
        return Icons.audio_file_rounded;
      case 'DOC':
      case 'DOCX':
      case 'TXT':
        return Icons.description_rounded;
      case 'DART':
      case 'JS':
      case 'TS':
      case 'PY':
      case 'HTML':
      case 'CSS':
        return Icons.code_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Future<void> _openAttachment(BuildContext context, String url,
      {String? fileName, bool isImage = false}) async {
    if (isImage) {
      unawaited(showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.black.withValues(alpha: 0.94),
          insetPadding: const EdgeInsets.all(12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Stack(
            alignment: Alignment.topRight,
            children: [
              Center(
                child: InteractiveViewer(
                  maxScale: 4.0,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(url, fit: BoxFit.contain),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        icon: const Icon(Icons.download_rounded,
                            color: Colors.white),
                        tooltip: 'Download file',
                        onPressed: () => _downloadFile(
                            context, url, fileName ?? 'image.png'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        icon:
                            const Icon(Icons.close_rounded, color: Colors.white),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ));
      return;
    }
    await _downloadFile(context, url, fileName ?? 'attachment.file');
  }
}

bool _isSameDay(DateTime? a, DateTime? b) {
  if (a == null || b == null) return false;
  final localA = a.toLocal();
  final localB = b.toLocal();
  return localA.year == localB.year &&
      localA.month == localB.month &&
      localA.day == localB.day;
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final text = _formatDividerDate(date);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  String _formatDividerDate(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final itemDate = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(itemDate).inDays;
    if (diffDays == 0) return 'Today';
    if (diffDays == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    if (local.year == now.year) {
      return '${months[local.month - 1]} ${local.day}';
    }
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }
}

/// Tiny pill under a bubble: emoji plus a count once more than one user
/// picked it; filled when the count includes me.
class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.emoji,
    required this.count,
    required this.highlighted,
  });

  final String emoji;
  final int count;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: highlighted
            ? scheme.primary
            : scheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 12)),
          if (count > 1) ...[
            const SizedBox(width: 3),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: highlighted ? scheme.onPrimary : scheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Messages stream for a conversation, parameterized by page limit.
final messagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, (String, int)>((ref, params) {
  return ref
      .watch(chatRepositoryProvider)
      .watchMessages(params.$1, limit: params.$2);
});

/// Live conversation doc for the open thread — drives the typing indicator
/// (typingA/typingB heartbeats on the conversation document).
final threadConversationProvider = StreamProvider.autoDispose
    .family<Conversation?, String>((ref, conversationId) {
  return ref
      .watch(chatRepositoryProvider)
      .watchConversation(conversationId);
});

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF232530) : const Color(0xFFF1F3F5),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: _animController,
          builder: (context, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                final offset = (index * 0.2);
                final t = (_animController.value - offset) % 1.0;
                final bounce = (t < 0.5 ? t * 2 : (1 - t) * 2);
                return Container(
                  margin: EdgeInsets.only(right: index < 2 ? 4 : 0),
                  width: 6.5,
                  height: 6.5,
                  transform: Matrix4.translationValues(0, -bounce * 4, 0),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor
                        .withValues(alpha: 0.35 + (bounce * 0.65)),
                    shape: BoxShape.circle,
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}
