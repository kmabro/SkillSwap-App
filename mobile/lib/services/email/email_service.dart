import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/config/app_config_values.dart';

/// Lifecycle emails (welcome, account deleted, …) sent through the SkillSwap
/// email proxy — see tools/email-service/server.py.
///
/// The Gmail credentials live ONLY on that server; the app holds the base
/// URL plus a shared API key (both non-secret by design: the key alone sends
/// mail *through the proxy's own rate limits and templates*, nothing more).
///
/// When unconfigured, every call is a silent no-op — lifecycle emails are a
/// nice-to-have and must never block or fail a user flow. Verification and
/// password-reset emails are Firebase's job and do not go through here.
class EmailService {
  EmailService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  // Getter, not const: the LAN dev proxy is debug-only (see AppConfigValues).
  static String get _base => AppConfigValues.emailApiBaseUrl;
  static const String _apiKey = AppConfigValues.emailApiKey;

  bool get isConfigured => _base.trim().isNotEmpty && _apiKey.trim().isNotEmpty;

  /// Fire-and-forget: never throws, never blocks the caller.
  void sendLifecycleEmail({
    required String to,
    required String template,
    String name = 'there',
    String username = '',
    String body = '',
  }) {
    if (!isConfigured) return;
    unawaited(_post(
      to: to,
      template: template,
      name: name,
      username: username,
      body: body,
    ));
  }

  Future<void> _post({
    required String to,
    required String template,
    required String name,
    required String username,
    required String body,
  }) async {
    final base = _base.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      final response = await _httpClient
          .post(
            Uri.parse('$base/api/email/send'),
            headers: {
              'Content-Type': 'application/json',
              'X-API-Key': _apiKey.trim(),
            },
            body: jsonEncode({
              'to': to,
              'template': template,
              'name': name,
              'username': username,
              'body': body,
            }),
          )
          .timeout(const Duration(seconds: 15));
      // Non-200s (401/429/5xx) are logged nowhere user-facing on purpose:
      // lifecycle email delivery is best-effort by design.
      assert(() {
        if (response.statusCode != 200) {
          // ignore: avoid_print
          print('EmailService: proxy returned HTTP ${response.statusCode}');
        }
        return true;
      }());
    } catch (_) {
      // Deliberately swallowed: an email outage must never surface in the UI.
    }
  }
}
