import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/chat_message.dart';
import '../../../services/ai/ai_service.dart';
import '../../../services/repository_providers.dart';

/// Gmail-style smart replies: three short AI suggestions shown above the
/// composer when the last message is from the other party. Tapping one
/// fills the composer; the user still sends it themselves.
class SmartRepliesBar extends ConsumerStatefulWidget {
  const SmartRepliesBar({
    super.key,
    required this.conversationId,
    required this.myUid,
    required this.otherUid,
    required this.messages,
    required this.onPick,
  });

  final String conversationId;
  final String myUid;
  final String otherUid;
  final List<ChatMessage> messages;
  final ValueChanged<String> onPick;

  @override
  ConsumerState<SmartRepliesBar> createState() => _SmartRepliesBarState();
}

class _SmartRepliesBarState extends ConsumerState<SmartRepliesBar> {
  List<String>? _replies;
  bool _loading = false;
  String? _fetchedFor;
  Timer? _debounce;

  bool get _shouldShow {
    if (widget.messages.isEmpty) return false;
    final last = widget.messages.last;
    if (last.isSystem) return false;
    return last.senderUid != widget.myUid; // I am the one who should reply
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeFetch());
  }

  @override
  void didUpdateWidget(SmartRepliesBar old) {
    super.didUpdateWidget(old);
    _maybeFetch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _maybeFetch() {
    if (!_shouldShow) {
      if (mounted && (_replies != null || _loading)) {
        setState(() {
          _replies = null;
          _loading = false;
        });
      }
      return;
    }
    final key = widget.messages.last.id;
    if (key == _fetchedFor || _loading) return;
    _debounce?.cancel();
    // Small debounce so rapid stream updates don't fire parallel requests.
    _debounce = Timer(const Duration(milliseconds: 600), () => _fetch(key));
  }

  Future<void> _fetch(String key) async {
    final ai = ref.read(aiServiceProvider);
    if (!ai.isConfigured) return;
    setState(() {
      _loading = true;
    });
    try {
      final other =
          await ref.read(userRepositoryProvider).getUser(widget.otherUid);
      final me = ref.read(meProvider).value;
      final recent = widget.messages.length > 6
          ? widget.messages.sublist(widget.messages.length - 6)
          : widget.messages;
      final replies = await ai.smartReplies(
        myName: me?.name ?? 'Me',
        theirName: other?.name ?? 'Them',
        recent: [
          for (final m in recent) (m.senderUid != widget.myUid, m.text),
        ],
      );
      if (!mounted) return;
      setState(() {
        _replies = replies;
        _loading = false;
        _fetchedFor = key;
      });
    } catch (_) {
      if (!mounted) return;
      // Silent failure — suggestions are a bonus, never noise.
      setState(() {
        _replies = const [];
        _loading = false;
        _fetchedFor = key;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_shouldShow || _loading || (_replies?.isEmpty ?? true)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(left: 8, right: 8, top: 6),
      child: SizedBox(
        height: 38,
        child: Row(
          children: [
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _replies!.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final reply = _replies![i];
                  return ActionChip(
                    avatar: Icon(Icons.auto_awesome,
                        size: 13,
                        color: Theme.of(context).colorScheme.primary),
                    label: Text(reply,
                        style: const TextStyle(fontSize: 12.5)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => widget.onPick(reply),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
