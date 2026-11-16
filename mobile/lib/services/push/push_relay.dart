import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config_values.dart';

/// Push dispatch through the SkillSwap services proxy
/// (tools/email-service/server.py → POST /api/push/send).
///
/// In-app notifications live in Firestore; this relay additionally delivers
/// them through FCM so they arrive while the app is closed. Uses the same
/// shared key + base URL as the email proxy (one small server, two jobs).
/// Every call is fire-and-forget: push is an enhancement, never a dependency.
class PushRelay {
  PushRelay._();

  // Getter, not const: the LAN dev proxy is debug-only (see AppConfigValues).
  static String get _base => AppConfigValues.emailApiBaseUrl;
  static const String _apiKey = AppConfigValues.emailApiKey;

  static bool get isConfigured => _base.trim().isNotEmpty && _apiKey.trim().isNotEmpty;

  static final http.Client _client = http.Client();

  /// Deliver one push to [toUid]'s registered device (no-op when the proxy
  /// is unconfigured or the user has no token — the server decides).
  static void send({
    required String toUid,
    required String body,
    String title = 'SkillSwap',
    String route = '',
  }) {
    if (!isConfigured || toUid.isEmpty || body.trim().isEmpty) return;
    unawaited(() async {
      // Respect the recipient is impossible client-side; mutes apply to MY
      // own feed, so relay everything the app chose to notify about.
      await _post('/api/push/send', {
        'toUid': toUid,
        'title': title,
        'body': body,
        'route': route,
      });
    }());
  }

  /// Admin broadcast to every registered device.
  static Future<String?> broadcast({
    required String title,
    required String body,
    String route = '',
  }) async {
    if (!isConfigured) {
      return 'Push relay is not configured — set emailApiBaseUrl in '
          'app_config_values.dart.';
    }
    // The relay requires a real admin: it verifies this Firebase ID token and
    // checks the caller's role, because the shared API key ships inside the
    // APK and is not an authorization.
    String? idToken;
    try {
      idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {
      idToken = null;
    }
    if (idToken == null || idToken.isEmpty) {
      return 'Your session expired — sign in again to send a broadcast.';
    }
    try {
      final response = await _client
          .post(
            Uri.parse('${_base.trim().replaceAll(RegExp(r'/+$'), '')}'
                '/api/push/broadcast'),
            headers: {
              'Content-Type': 'application/json',
              'X-API-Key': _apiKey.trim(),
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode({
              'title': title,
              'body': body,
              'route': route,
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return null;
      return 'Broadcast failed (HTTP ${response.statusCode}).';
    } catch (_) {
      return 'Could not reach the push relay.';
    }
  }

  static Future<void> _post(String path, Map<String, String> payload) async {
    try {
      await _client
          .post(
            Uri.parse('${_base.trim().replaceAll(RegExp(r'/+$'), '')}$path'),
            headers: {
              'Content-Type': 'application/json',
              'X-API-Key': _apiKey.trim(),
            },
            // jsonEncode, not string interpolation: a newline or control
            // character in a chat preview used to produce invalid JSON and a
            // silent 400 from the relay.
            body: jsonEncode({
              'toUid': payload['toUid'] ?? '',
              'title': payload['title'] ?? '',
              'body': payload['body'] ?? '',
              'route': payload['route'] ?? '',
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Silent by design.
    }
  }

}
