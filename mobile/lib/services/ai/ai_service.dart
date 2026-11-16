import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config_values.dart';
import '../../domain/models/learning_plan.dart';

/// One AI client for every smart feature (assistant excluded — it owns its
/// history/rate-limit semantics): learning plans, smart replies and review
/// sentiment. Uses the same Groq key as the assistant (git-ignored config).
class AiService {
  AiService({http.Client? httpClient, String? apiKey})
      : _httpClient = httpClient ?? http.Client(),
        apiKey = apiKey ??
            (const String.fromEnvironment('GROQ_API_KEY').trim().isNotEmpty
                ? const String.fromEnvironment('GROQ_API_KEY')
                : AppConfigValues.groqApiKey);

  final http.Client _httpClient;
  final String apiKey;

  static const _endpoint = 'https://api.groq.com/openai/v1/chat/completions';

  bool get isConfigured => apiKey.trim().isNotEmpty;

  Future<String> _complete({
    required String system,
    required String user,
    double temperature = 0.4,
    int maxTokens = 900,
  }) async {
    if (!isConfigured) {
      throw const AiUnavailableException();
    }
    final response = await _httpClient
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': AppConfigValues.groqModelPrimary,
            'messages': [
              {'role': 'system', 'content': system},
              {'role': 'user', 'content': user},
            ],
            'temperature': temperature,
            'max_tokens': maxTokens,
          }),
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode == 429) throw const AiBusyException();
    if (response.statusCode != 200) throw const AiUnavailableException();

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = data['choices'] as List?;
    return (choices?.firstOrNull?['message']?['content'] as String?) ?? '';
  }

  /// Strips a fenced ```json block if the model added one.
  static String _extractJson(String raw) {
    var text = raw.trim();
    final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
    if (fence != null) text = fence.group(1)!;
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) text = text.substring(start, end + 1);
    return text;
  }

  // ─────────────────────────────────────────────── AI learning plan ──

  /// Generates a structured 4-week plan for one skill pair. Throws
  /// [AiException] subtypes on failure; JSON is parsed defensively — the
  /// plan is a suggestion, never a hard dependency.
  Future<LearningPlan> generateLearningPlan({
    required String teachSkill,
    required String learnSkill,
    required String learnerLevel,
    required String teacherLevel,
  }) async {
    final raw = await _complete(
      system: '''
You design practical peer-learning curriculums for SkillSwap, a skill
exchange app. Reply with STRICT JSON only — no prose, no markdown fences.

Schema:
{"weeks":[{"focus":"...","goals":["...","...","..."],"sessionIdea":"...",
"resources":[{"title":"...","url":"..."}]}]}
Exactly 4 weeks. goals: 2-3 short actionable items each. sessionIdea: one
concrete idea for their video session that week. resources: 1-2 REAL,
well-known free resources (official docs, freeCodeCamp, MDN, YouTube
channels, etc.) — never invent URLs; prefer root domains when unsure.
Learner level and teacher level matter: match the difficulty.''',
      user: 'Teach: $teachSkill (teacher level: $teacherLevel)\n'
          'Learn: $learnSkill (learner level: $learnerLevel)',
      temperature: 0.4,
      maxTokens: 1100,
    );
    try {
      return LearningPlan.fromJson(
          jsonDecode(_extractJson(raw)) as Map<String, dynamic>);
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiUnavailableException();
    }
  }

  // ────────────────────────────────────────────────────── translate ──

  /// Translates a chat message into [targetLanguage] (an English language
  /// name, e.g. "English", "Urdu", "Spanish").
  Future<String> translate(String text, String targetLanguage) async {
    final raw = await _complete(
      system: 'You are a translation engine. Translate the user text into '
          '$targetLanguage. Reply with ONLY the translation — no quotes, no '
          'explanations, no language names. Preserve tone and emoji.',
      user: text,
      temperature: 0.1,
      maxTokens: 400,
    );
    final out = raw.trim();
    if (out.isEmpty) throw const AiUnavailableException();
    return out;
  }

  // ───────────────────────────────────────────────── session recap ──

  /// Two-to-four sentence recap of what the pair achieved, written from the
  /// shared learning log when available.
  Future<String> generateSessionRecap({
    required String teacherName,
    required String learnerName,
    required String teachSkill,
    required String learnSkill,
    required List<String> logEntries,
  }) async {
    final log = logEntries.isEmpty
        ? '(no notes were kept — infer a plausible, modest recap from the '
            'skill pair alone and keep it generic)'
        : logEntries.take(12).map((e) => '- $e').join('\n');
    final raw = await _complete(
      system: '''
You write short completion recaps for SkillSwap, a peer skill-exchange app.
Given a shared learning log and the skill pair, write 2-4 warm, specific
sentences summarising what the two partners taught each other and one
sensible next step for each. Plain text only — no headings, no markdown,
no bullet lists. Never invent facts beyond the log.''',
      user: 'Teacher: $teacherName teaches $teachSkill\n'
          'Learner: $learnerName learns $learnSkill\n'
          'Shared learning log:\n$log',
      temperature: 0.5,
      maxTokens: 220,
    );
    final text = raw.trim();
    if (text.isEmpty) throw const AiUnavailableException();
    return text;
  }

  // ───────────────────────────────────────────────────── icebreakers ──

  /// One natural opening line for a new match, grounded in the skill pair.
  Future<String> icebreaker({
    required String myName,
    required String theirName,
    required String iTeach,
    required String iLearn,
  }) async {
    final raw = await _complete(
      system: '''
You write first-message icebreakers for SkillSwap, a peer skill-exchange
app. Reply with STRICT JSON only: {"message":"..."}
One single message, 120 characters or fewer, first-person (from myName),
friendly and specific to the skill pair — no greetings clichés like "Hi, I
am...". Reference what I will teach them or what I want to learn.''',
      user: 'From $myName to $theirName. '
          'I teach $iTeach. I want to learn $iLearn.',
      temperature: 0.7,
      maxTokens: 80,
    );
    try {
      final decoded = jsonDecode(_extractJson(raw)) as Map<String, dynamic>;
      final message = (decoded['message'] as String?)?.trim() ?? '';
      if (message.isEmpty) throw const AiUnavailableException();
      return message;
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiUnavailableException();
    }
  }

  // ─────────────────────────────────────────────────── smart replies ──

  /// Three short reply suggestions for the current chat thread. [recent] is
  /// oldest→newest (isOtherParty, text).
  Future<List<String>> smartReplies({
    required String myName,
    required String theirName,
    required List<(bool, String)> recent,
  }) async {
    if (recent.isEmpty) return const [];
    final transcript = StringBuffer();
    for (final (fromOther, text) in recent) {
      transcript.writeln('${fromOther ? 'Them' : 'Me'}: $text');
    }
    final raw = await _complete(
      system: '''
You suggest instant chat replies inside SkillSwap, a skill-exchange app.
The transcript labels the two sides as "Me" (the user who will see the
suggestions) and "Them" (their chat partner). The LAST line is from Them.
Reply with STRICT JSON only: {"replies":["...","...","..."]}
Exactly 3 suggested replies that Me could send right now: each 60
characters or fewer, natural and friendly, first-person, no quotes inside.
Vary intent: e.g. confirm/accept, ask one useful question, propose a time.''',
      user: transcript.toString(),
      temperature: 0.6,
      maxTokens: 160,
    );
    try {
      final decoded =
          jsonDecode(_extractJson(raw)) as Map<String, dynamic>;
      final replies = (decoded['replies'] as List?)
          ?.whereType<String>()
          .where((r) => r.trim().isNotEmpty && r.length <= 80)
          .take(3)
          .toList();
      return replies ?? const [];
    } on AiException {
      rethrow;
    } catch (_) {
      return const [];
    }
  }

  // ───────────────────────────────────────────── review sentiment ──

  /// Returns a short nudge reason when [feedback] reads angry/abusive, or
  /// null when it is fine (or AI is unavailable — never block on AI).
  Future<String?> harshFeedbackNudge(String feedback) async {
    if (feedback.trim().length < 12) return null;
    try {
      final raw = await _complete(
        system: '''
You screen peer-feedback drafts for SkillSwap. Classify the draft's tone.
Reply STRICT JSON: {"harsh": true|false, "reason": "one short sentence"}
harsh=true only for clearly angry, insulting, abusive or threatening text —
not for honest criticism or a low star rating with polite wording.''',
        user: feedback,
        temperature: 0.0,
        maxTokens: 80,
      );
      final decoded =
          jsonDecode(_extractJson(raw)) as Map<String, dynamic>;
      if (decoded['harsh'] == true) {
        final reason = decoded['reason'];
        return reason is String && reason.trim().isNotEmpty
            ? reason.trim()
            : 'It reads harsher than you may intend.';
      }
      return null;
    } catch (_) {
      return null; // screening is best-effort — never block the review
    }
  }
}

class AiException implements Exception {
  const AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class AiUnavailableException extends AiException {
  const AiUnavailableException()
      : super('AI is not available right now — try again in a moment.');
}

class AiBusyException extends AiException {
  const AiBusyException()
      : super('AI is busy — wait a few seconds and try again.');
}

final aiServiceProvider = Provider<AiService>((ref) => AiService());
