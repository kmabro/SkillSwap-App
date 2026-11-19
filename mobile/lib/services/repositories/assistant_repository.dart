import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../domain/logic/validators.dart';

abstract class AssistantRepository {
  bool get isConfigured;
  Future<String> sendMessage(String message);
  Future<void> reset();
  /// History entries are positional records: (isUser, text).
  Future<List<(bool, String)>> loadHistory();
  Future<void> saveHistory(List<(bool, String)> history);
}

/// Chatbot client that proxies to the existing Flask endpoint
/// (`POST {base}/api/chat` → `{"response": "..."}`). The Groq API key stays
/// server-side — it is never embedded in the app.
class HttpAssistantRepository implements AssistantRepository {
  HttpAssistantRepository({String? baseUrl})
      : _baseUrl = (baseUrl == null || baseUrl.trim().isEmpty)
            ? null
            : baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  final String? _baseUrl;
  static const _historyKey = 'skillswap_chat_messages';

  final List<DateTime> _requestTimes = [];

  @override
  bool get isConfigured => _baseUrl != null;

  /// Client-side mirror of the web rate limit (12 requests / 60 s).
  bool get _rateLimited {
    final cutoff = DateTime.now().subtract(
        const Duration(seconds: AppConstants.chatRateWindowSeconds));
    _requestTimes.removeWhere((t) => t.isBefore(cutoff));
    return _requestTimes.length >= AppConstants.chatRateMaxRequests;
  }

  @override
  Future<String> sendMessage(String message) async {
    final validationError = Validators.chatMessage(message);
    if (validationError != null) throw ValidationFailure(validationError);
    if (_baseUrl == null) {
      throw const UnavailableFailure(
          'Skilly is not configured for this build. Provide '
          'ASSISTANT_API_BASE_URL at build time (see mobile/README.md).');
    }
    if (_rateLimited) {
      throw const UnavailableFailure(
          'Service is temporarily busy. Please wait a moment and try again.');
    }

    _requestTimes.add(DateTime.now());
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'message': message}),
          )
          .timeout(const Duration(seconds: 25));

      switch (response.statusCode) {
        case 200:
          final body = jsonDecode(response.body);
          final text = (body['response'] as String?)?.trim() ?? '';
          if (text.isEmpty) {
            return 'AI is not responding right now. Please try again.';
          }
          return text;
        case 400:
          final body = jsonDecode(response.body);
          throw ValidationFailure(
              (body['response'] as String?) ?? 'Please enter a message.');
        case 429:
          throw const UnavailableFailure(
              'Service is temporarily busy. Please wait a moment and try '
              'again.');
        default:
          throw const NetworkFailure(
              'Something went wrong. Please try again.');
      }
    } on ValidationFailure {
      rethrow;
    } on Failure {
      rethrow;
    } catch (_) {
      throw const NetworkFailure(
          'Could not reach Skilly. Check your connection.');
    }
  }

  @override
  Future<void> reset() async {
    if (_baseUrl == null) return;
    try {
      await http
          .post(Uri.parse('$_baseUrl/api/chat/reset'))
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Reset is best-effort (web behavior is identical).
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  @override
  Future<List<(bool, String)>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_historyKey) ?? [];
    return raw.map((entry) {
      final parts = entry.split('||');
      if (parts.length < 2) return (false, entry);
      return (parts[0] == 'u', parts.sublist(1).join('||'));
    }).toList();
  }

  @override
  Future<void> saveHistory(List<(bool, String)> history) async {
    final prefs = await SharedPreferences.getInstance();
    // Keep the last 24 turns (web parity).
    final trimmed = history.length > 24 ? history.sublist(history.length - 24) : history;
    await prefs.setStringList(
      _historyKey,
      trimmed.map((e) => '${e.$1 ? 'u' : 'a'}||${e.$2}').toList(),
    );
  }
}

/// Direct-to-Groq chatbot (OpenAI-compatible endpoint). Ports the web app's
/// assistant: the same strict SkillSwap-scoped system prompt, primary +
/// fallback models, 12 req/60 s rate limit, and the same fixed fallback
/// sentence when context is insufficient. The key arrives via
/// --dart-define=GROQ_API_KEY at build time — never committed to source
/// control, and for public distribution a proxy backend is preferred so the
/// key never ships inside the APK at all.
class GroqAssistantRepository implements AssistantRepository {
  GroqAssistantRepository({
    required this.apiKey,
    required this.primaryModel,
    this.fallbackModels = const [],
    http.Client? httpClient,
  })  : _models = _dedupModels(primaryModel, fallbackModels),
        _httpClient = httpClient ?? http.Client();

  /// Primary first, then fallbacks, trimmed and deduped (order preserved).
  static List<String> _dedupModels(String primary, List<String> fallbacks) {
    return {
      primary,
      ...fallbacks.map((m) => m.trim()).where((m) => m.isNotEmpty),
    }.toList();
  }

  final String apiKey;
  final String primaryModel;
  final List<String> fallbackModels;
  final List<String> _models;
  final http.Client _httpClient;
  static const _historyKey = 'skillswap_chat_messages';
  static const _endpoint =
      'https://api.groq.com/openai/v1/chat/completions';

  final List<DateTime> _requestTimes = [];

  static const _systemPrompt = '''
You are Skilly, the dedicated AI assistant exclusively for the SkillSwap app.

Your mission is to help users understand, navigate, and get the most out of SkillSwap based strictly on the verified application features and workflows described below.

CRITICAL RULES & BOUNDARIES:
- Answer ONLY about actual SkillSwap features, workflows, and functionality.
- Never invent features, policies, buttons, or workflows that do not exist.
- SkillSwap does NOT have gamified badges or levels. Exchanges use direct 1-to-5 star ratings and written reviews. Never invent badges.
- Provide accurate, helpful, friendly, and concise answers (typically 2-4 sentences or clear bullet points).
- If a user asks ANYTHING unrelated to SkillSwap (such as general programming, math, weather, news, trivia, or other topics), you MUST respond politely with this exact sentence:
"I'm here to help you with the SkillSwap app. If you have any questions about using SkillSwap, just let me know!"

VERIFIED PLATFORM CAPABILITIES & WORKFLOWS (SkillSwap Mobile App):
1. Skills Management:
   - Users list skills they teach ("Offered Skills") and skills they want to learn ("Wanted Skills").
   - Each skill includes: title, category (Web Development, Mobile Apps, UI/UX Design, Language Learning, Data Science, etc.), proficiency level (Beginner, Intermediate, Advanced), and description.
   - Users can add, edit, or delete skills via Home ("My skills") or the Profile screen.

2. AI Matchmaker & "For You" Matches:
   - The "For You" tab in Explore pairs users who have reciprocal skill matches: User A teaches what User B wants, and User B teaches what User A wants.
   - Each match displays a compatibility score (e.g., 95% match).
   - Filterable by skill, category, experience level, and user availability.

3. Exchange Requests & Counter-Offers:
   - To propose a swap, tap "Send Request", choosing the skill you will teach and the skill you want in return, plus an optional note.
   - The recipient can:
     * Accept the request.
     * Decline the request.
     * Send a Counter-Offer: propose swapping a different skill if they want to teach or learn another subject instead.
   - Request lifecycle: Pending -> Countered -> Accepted -> Awaiting Confirmation -> Completed (or Rejected/Terminated).

4. 1-on-1 Video Sessions:
   - When an exchange request is Accepted, the app generates a secure Jitsi video meeting room.
   - Either participant taps "Join meeting" directly inside the session screen for real-time video/audio learning.
   - Live presence tracks whether participants are currently online in the session.

5. Direct Messaging:
   - Swap partners can message each other directly with text, photos, and file attachments to coordinate session dates, agendas, and follow-ups.

6. Reviews & Ratings:
   - Once a session or exchange is finished, either partner marks it "Completed".
   - The other partner confirms completion.
   - Both users then submit a 1 to 5 star rating and written review.
   - Reviews update the user's average rating shown on their public profile.

7. Explore & Popular Categories:
   - Browse skills across 12 popular dynamic disciplines (Web Development, Mobile Apps, UI/UX Design, Data Science, Language Learning, Business & Marketing, Graphic Design, Music & Audio, Photography, Video Editing, Writing & Content, AI & Machine Learning).
   - Search the Community for peers by name or username.

8. User Availability:
   - Users can toggle their status: Available, Busy, or Unavailable directly from the Home header.

9. Notifications:
   - Alerts for incoming requests, counter-offers, session reminders, ratings, and new matching peers.
''';

  @override
  bool get isConfigured => apiKey.trim().isNotEmpty;

  bool get _rateLimited {
    final cutoff = DateTime.now().subtract(
        const Duration(seconds: AppConstants.chatRateWindowSeconds));
    _requestTimes.removeWhere((t) => t.isBefore(cutoff));
    return _requestTimes.length >= AppConstants.chatRateMaxRequests;
  }

  @override
  Future<String> sendMessage(String message) async {
    final validationError = Validators.chatMessage(message);
    if (validationError != null) throw ValidationFailure(validationError);
    if (_rateLimited) {
      throw const UnavailableFailure(
          'You are sending messages quickly — wait a moment and try again.');
    }
    _requestTimes.add(DateTime.now());

    final history = await loadHistory();
    final context = history.length > 8 ? history.sublist(history.length - 8) : history;

    Object? lastError;
    for (final model in _models) {
      try {
        final reply = await _callGroq(model, message, context);
        return reply;
      } on ValidationFailure {
        rethrow; // bad key / setup problem — no point trying other models
      } catch (e) {
        lastError = e;
      }
    }
    throw NetworkFailure(
        'Assistant is unreachable right now. ${lastError ?? ''}'.trim());
  }

  Future<String> _callGroq(
      String model, String message, List<(bool, String)> context) async {
    final messages = <Map<String, String>>[
      {'role': 'system', 'content': _systemPrompt},
      for (final (isUser, text) in context)
        {'role': isUser ? 'user' : 'assistant', 'content': text},
      {'role': 'user', 'content': message},
    ];
    final response = await _httpClient
        .post(
          Uri.parse(_endpoint),
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'messages': messages,
            'temperature': 0.25,
            'max_tokens': 500,
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ValidationFailure(
          'Skilly API key was rejected — check groqApiKey in '
          'app_config_values.dart (it must start with gsk_).');
    }
    if (response.statusCode == 429) {
      throw const UnavailableFailure(
          'Skilly is busy — wait a few seconds and try again.');
    }
    if (response.statusCode != 200) {
      throw Exception('Groq HTTP ${response.statusCode}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = data['choices'] as List?;
    final content =
        choices?.firstOrNull?['message']?['content'] as String? ?? '';
    final trimmed = content.trim();
    return trimmed.isEmpty
        ? "I'm here to help you with the SkillSwap app. If you have any questions about using SkillSwap, just let me know!"
        : trimmed;
  }

  @override
  Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  @override
  Future<List<(bool, String)>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_historyKey) ?? const [];
    return raw
        .map((entry) {
          final isUser = entry.startsWith('1|');
          return (isUser, entry.substring(2));
        })
        .toList();
  }

  @override
  Future<void> saveHistory(List<(bool, String)> history) async {
    final prefs = await SharedPreferences.getInstance();
    final capped = history.length > 24 ? history.sublist(history.length - 24) : history;
    await prefs.setStringList(
      _historyKey,
      [for (final (isUser, text) in capped) '${isUser ? 1 : 0}|$text'],
    );
  }
}
