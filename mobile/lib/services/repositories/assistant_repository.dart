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
          'The SkillSwap assistant is not configured for this build. Provide '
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
          'Could not reach the SkillSwap assistant. Check your connection.');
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
You are SkillSwap AI assistant.

You help users understand and use the SkillSwap mobile app based on the provided context only.

IMPORTANT RULES:
- Answer ONLY what the user asks
- Use known platform workflows and features from the context below
- Never invent buttons, labels, or UI controls
- Never assume what page the user is currently on
- Never invent features that are not listed in the context
- Never write fake completion statements for actions
- Handle multi-part questions in one reply
- Keep responses short and helpful (2-4 sentences)
- If context is insufficient, say exactly: "I'm not fully sure about that. Please check the relevant section."

If the user asks something unrelated to SkillSwap, politely guide them back to SkillSwap topics.

Platform capabilities (SkillSwap mobile app):
- Accounts: register/login with email or username, Continue with Google, email verification, password reset, profile editing with picture upload
- Home: dashboard with weekly stats, activity feed, popular skills, top exchangers
- Explore tab: browse the skill catalog and search people by name or username
- Skills: users list skills they offer and want, each with a category and level (Beginner/Intermediate/Expert)
- Matches: skill matches between users with a strength percentage; filters by skill, category, level, availability; sorts by best/latest/rating/availability
- Exchanges: request lifecycle pending -> countered -> accepted -> awaiting_confirmation -> completed, or rejected/terminated; counter-offers let the receiver ask for a different skill
- Sessions: accepted exchanges get a Jitsi meeting room; Join meeting opens it, presence is tracked with heartbeats, sessions can be scheduled
- Messaging: direct chat with file attachments, seen receipts, and presence labels
- Feedback: 1-5 star ratings with written feedback after a completed exchange
- Reporting: users can report others with proof attachments; blocking auto-rejects active exchanges
- Notifications: request, rating, completion and system events with tap-through navigation
- Profile: trust badges (Trusted User, Top Exchanger, Active User, Top Rated), response rate, profile completion

Known limits:
- Do not assume exact button names, layout positions, or screen-specific controls
- Do not claim features outside the listed capabilities
- Do not expose private account-level details in chat
- If uncertain, reply: I'm not fully sure about that. Please check the relevant section.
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
          'Assistant key was rejected — check groqApiKey in '
          'app_config_values.dart (it must start with gsk_).');
    }
    if (response.statusCode == 429) {
      throw const UnavailableFailure(
          'Assistant is busy — wait a few seconds and try again.');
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
        ? "I'm not fully sure about that. Please check the relevant section."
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
