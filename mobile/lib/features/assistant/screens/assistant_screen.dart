import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/states.dart';
import '../../../core/widgets/three_d_elements.dart';
import '../../../services/repository_providers.dart';

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focusNode = FocusNode();
  final _messages = <(bool, String)>[];
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? customText]) async {
    final text = (customText ?? _controller.text).trim();
    if (text.isEmpty || _busy) return;
    Haptics.light();
    final repo = ref.read(assistantRepositoryProvider);
    setState(() {
      _busy = true;
      _messages.add((true, text));
      if (customText == null) _controller.clear();
    });
    _scrollToBottom();
    try {
      final reply = await repo.sendMessage(text);
      if (mounted) setState(() => _messages.add((false, reply)));
    } catch (e) {
      if (mounted) {
        final errText = e.toString().replaceFirst(RegExp(r'^[A-Za-z]+Exception: '), '');
        setState(() => _messages.add((false, errText)));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        await repo.saveHistory(_messages);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _reset() async {
    Haptics.selection();
    await ref.read(assistantRepositoryProvider).reset();
    if (!mounted) return;
    setState(() => _messages.clear());
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(assistantRepositoryProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!_loaded) {
      _loaded = true;
      repo.loadHistory().then((history) {
        if (mounted) setState(() => _messages.addAll(history));
      });
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryColor.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.smart_toy_rounded, size: 20, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Text(
              'Skilly',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: 'New chat',
              child: Material(
                color: Colors.white.withValues(alpha: 0.18),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  icon: const Icon(Icons.add_comment_rounded, size: 20, color: Colors.white),
                  tooltip: 'New chat',
                  onPressed: () async {
                    if (_messages.isEmpty) {
                      showAppMessage(context, 'Already in a new chat');
                      return;
                    }
                    await _reset();
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      body: MeshAtmosphere(
        child: !repo.isConfigured
            ? const EmptyState(
                icon: Icons.smart_toy_outlined,
                title: 'Skilly is not configured',
                message:
                    'Provide GROQ_API_KEY at build time or configure '
                    'ASSISTANT_API_BASE_URL to start chatting with Skilly.',
              )
            : Column(
                children: [
                  Expanded(
                    child: _messages.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                            children: [
                              Container(
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? AppTheme.darkSurface.withValues(alpha: 0.90)
                                      : Colors.white.withValues(alpha: 0.95),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : AppTheme.primaryColor.withValues(alpha: 0.14),
                                    width: 1.2,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: isDark ? 0.20 : 0.08),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppTheme.primaryColor.withValues(alpha: 0.35),
                                            blurRadius: 14,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(Icons.smart_toy_rounded,
                                          size: 34, color: Colors.white),
                                    ),
                                    const SizedBox(height: 14),
                                    const Text(
                                      "Hi, I'm Skilly!",
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      "I'm here to help you learn and share knowledge on SkillSwap. Ask me anything about finding matches, sending swap requests, live video sessions, and more!",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.45,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: isDark ? 0.70 : 0.65),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                'Suggested questions',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final q in const [
                                    'How does SkillSwap work?',
                                    'How do skill matches work?',
                                    'How do I propose an exchange?',
                                    'How do 1-on-1 video sessions work?',
                                    'How do I manage my skills?',
                                    'Is SkillSwap free to use?',
                                  ])
                                    ActionChip(
                                      avatar: const Icon(Icons.help_outline_rounded,
                                          size: 15, color: AppTheme.primaryColor),
                                      label: Text(q),
                                      labelStyle: const TextStyle(
                                          fontSize: 12, fontWeight: FontWeight.w600),
                                      backgroundColor: isDark
                                          ? AppTheme.darkSurface.withValues(alpha: 0.85)
                                          : Colors.white.withValues(alpha: 0.95),
                                      side: BorderSide(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.12)
                                            : AppTheme.primaryColor.withValues(alpha: 0.18),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      onPressed: _busy ? null : () => _send(q),
                                    ),
                                ],
                              ),
                            ],
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            itemCount: _messages.length + (_busy ? 1 : 0),
                            itemBuilder: (context, i) {
                              if (i == _messages.length) {
                                return Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(vertical: 6),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF232035)
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isDark
                                            ? Colors.white.withValues(alpha: 0.10)
                                            : AppTheme.primaryColor.withValues(alpha: 0.12),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            valueColor: AlwaysStoppedAnimation<Color>(
                                                AppTheme.primaryColor),
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Skilly is thinking…',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.primaryColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }
                              final m = _messages[i];
                              final isUser = m.$1;

                              if (isUser) {
                                return Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(vertical: 4),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                    constraints: BoxConstraints(
                                        maxWidth: MediaQuery.of(context).size.width * 0.78),
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      borderRadius: BorderRadius.only(
                                        topLeft: Radius.circular(18),
                                        topRight: Radius.circular(18),
                                        bottomLeft: Radius.circular(18),
                                        bottomRight: Radius.circular(4),
                                      ),
                                    ),
                                    child: Text(
                                      m.$2,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        margin: const EdgeInsets.only(top: 2, right: 8),
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                                          ),
                                        ),
                                        child: const Icon(Icons.smart_toy_rounded,
                                            size: 15, color: Colors.white),
                                      ),
                                      Flexible(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 10),
                                          constraints: BoxConstraints(
                                              maxWidth: MediaQuery.of(context).size.width * 0.78),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? const Color(0xFF232035)
                                                : Colors.white,
                                            borderRadius: const BorderRadius.only(
                                              topLeft: Radius.circular(4),
                                              topRight: Radius.circular(18),
                                              bottomLeft: Radius.circular(18),
                                              bottomRight: Radius.circular(18),
                                            ),
                                            border: Border.all(
                                              color: isDark
                                                  ? Colors.white.withValues(alpha: 0.10)
                                                  : AppTheme.primaryColor.withValues(alpha: 0.12),
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: isDark
                                                    ? Colors.black26
                                                    : Colors.black.withValues(alpha: 0.04),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Text.rich(
                                            TextSpan(
                                              children: renderInlineMarkdown(
                                                m.$2,
                                                TextStyle(
                                                  color: theme.colorScheme.onSurface,
                                                  fontSize: 14,
                                                  height: 1.42,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              decoration: BoxDecoration(
                                color: isDark ? AppTheme.darkSurface : Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: _focusNode.hasFocus
                                      ? AppTheme.primaryColor
                                      : (isDark
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : AppTheme.primaryColor.withValues(alpha: 0.20)),
                                  width: _focusNode.hasFocus ? 1.6 : 1.0,
                                ),
                                boxShadow: _focusNode.hasFocus
                                    ? [
                                        BoxShadow(
                                          color: AppTheme.primaryColor
                                              .withValues(alpha: 0.18),
                                          blurRadius: 10,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.04),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: TextField(
                                controller: _controller,
                                focusNode: _focusNode,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _send(),
                                maxLength: 500,
                                cursorColor: AppTheme.primaryColor,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDark ? Colors.white : AppTheme.textColor,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Ask Skilly about SkillSwap…',
                                  hintStyle: TextStyle(
                                    fontSize: 13.5,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0x991E1430),
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  errorBorder: InputBorder.none,
                                  disabledBorder: InputBorder.none,
                                  filled: false,
                                  fillColor: Colors.transparent,
                                  isDense: true,
                                  counterText: '',
                                  contentPadding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          PressableScale(
                            onTap: _busy ? null : () => _send(),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF6510B8), Color(0xFFA020F0)],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.primaryColor.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child:
                                  const Icon(Icons.send_rounded, size: 20, color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Renders the assistant's light markdown — Groq replies use `**bold**`,
/// `*italic*` and `` `code` ``, and raw asterisks in a chat bubble read like
/// a bug. Line structure (lists, blank lines) is plain text and already
/// renders fine; only inline spans are converted. Unmatched markers pass
/// through literally.
final _inlineMarkdownPattern = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`');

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
