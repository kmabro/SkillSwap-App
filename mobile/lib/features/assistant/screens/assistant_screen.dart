import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/states.dart';
import '../../../services/repository_providers.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <(bool, String)>[];
  bool _busy = false;
  bool _loaded = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _busy) return;
    unawaited(HapticFeedback.lightImpact());
    final repo = ref.read(assistantRepositoryProvider);
    setState(() {
      _busy = true;
      _messages.add((true, text));
      _controller.clear();
    });
    try {
      final reply = await repo.sendMessage(text);
      setState(() => _messages.add((false, reply)));
    } catch (e) {
      setState(() => _messages.add((false, e.toString())));
    } finally {
      setState(() => _busy = false);
      await repo.saveHistory(_messages);
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 60,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    }
  }

  Future<void> _reset() async {
    await ref.read(assistantRepositoryProvider).reset();
    setState(() => _messages.clear());
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(assistantRepositoryProvider);
    if (!_loaded) {
      _loaded = true;
      repo.loadHistory().then((history) {
        if (mounted) setState(() => _messages.addAll(history));
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('SkillSwap Assistant'),
        actions: [
          IconButton(icon: const Icon(Icons.restart_alt), onPressed: _reset),
        ],
      ),
      body: !repo.isConfigured
          ? const EmptyState(
              icon: Icons.smart_toy_outlined,
              title: 'Assistant not configured',
              message:
                  'Run with --dart-define=GROQ_API_KEY=... (development) or '
                  'point ASSISTANT_API_BASE_URL at a chat backend to enable '
                  'the SkillSwap assistant. See mobile/README.md.',
            )
          : Column(
              children: [
                Expanded(
                  child: _messages.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            const EmptyState(
                              icon: Icons.smart_toy_outlined,
                              title: 'Ask me about SkillSwap',
                              message:
                                  'I can explain matches, exchanges, sessions, '
                                  'ratings — anything about the app.',
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final q in const [
                                  'How do matches work?',
                                  'How do I start a session?',
                                  'What is a counter-offer?',
                                  'How do ratings and badges work?',
                                ])
                                  ActionChip(
                                    label: Text(q),
                                    onPressed: _busy
                                        ? null
                                        : () {
                                            _controller.text = q;
                                            _send();
                                          },
                                  ),
                              ],
                            ),
                          ],
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.all(12),
                          itemCount: _messages.length + (_busy ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (i == _messages.length) {
                              return const Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: EdgeInsets.all(8),
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            final m = _messages[i];
                            return Align(
                              alignment: m.$1
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.all(12),
                                constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.of(context).size.width *
                                            0.75),
                                decoration: BoxDecoration(
                                  color: m.$1
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text.rich(
                                  TextSpan(
                                    children: renderInlineMarkdown(
                                      m.$2,
                                      TextStyle(
                                          color: m.$1
                                              ? Colors.white
                                              : Colors.black87),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                SafeArea(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            maxLength: 500,
                            decoration: const InputDecoration(
                              hintText: 'Ask about SkillSwap…',
                              isDense: true,
                              counterText: '',
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.send),
                          onPressed: _busy ? null : _send,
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

/// Renders the assistant's light markdown — Groq replies use `**bold**`,
/// `*italic*` and `` `code` ``, and raw asterisks in a chat bubble read like
/// a bug. Line structure (lists, blank lines) is plain text and already
/// renders fine; only inline spans are converted. Unmatched markers pass
/// through literally.
final _inlineMarkdownPattern =
    RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`');

List<TextSpan> renderInlineMarkdown(String text, TextStyle base) {
  final spans = <TextSpan>[];
  var cursor = 0;
  for (final match in _inlineMarkdownPattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, match.start), style: base));
    }
    final (content, style) = match[1] != null
        ? (match[1]!, base.copyWith(fontWeight: FontWeight.w700))
        : match[2] != null
            ? (match[2]!, base.copyWith(fontStyle: FontStyle.italic))
            : (match[3]!, base.copyWith(fontFamily: 'monospace'));
    spans.add(TextSpan(text: content, style: style));
    cursor = match.end;
  }
  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: base));
  }
  return spans;
}
