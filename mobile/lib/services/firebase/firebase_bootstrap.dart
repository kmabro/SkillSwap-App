import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../core/config/firebase_config.dart';

/// Outcome of startup Firebase initialization. [failed] with a
/// [failureReason] means the app renders a configuration-required screen
/// instead of pretending to work.
class FirebaseBootstrap {
  FirebaseBootstrap._({
    required this.config,
    this.app,
    this.failureReason,
  });

  /// Explicit failure (missing config, timeout, plugin error). Lets the
  /// launch gate show an actionable screen with a retry button instead of
  /// leaving the user on the splash forever.
  factory FirebaseBootstrap.failed({
    required FirebaseConfig config,
    required String reason,
  }) =>
      FirebaseBootstrap._(config: config, failureReason: reason);

  final FirebaseConfig config;
  final FirebaseApp? app;
  final String? failureReason;

  bool get failed => app == null;

  FirebaseAuth get auth => FirebaseAuth.instanceFor(app: app!);

  FirebaseFirestore get firestore => FirebaseFirestore.instanceFor(app: app!);

  static Future<FirebaseBootstrap> initialize({
    required FirebaseConfig config,
  }) async {
    if (!config.canInitialize) {
      return FirebaseBootstrap.failed(
        config: config,
        reason: _missingConfigReason(config),
      );
    }

    try {
      // Hard ceiling: on a broken network this can otherwise block before the
      // first frame, freezing the launch screen forever. Timing out surfaces
      // a visible message the user can act on.
      final app = await _initializeApp(config).timeout(
        const Duration(seconds: 12),
        onTimeout: () => throw TimeoutException(
            'Firebase took too long to initialize — check your internet '
            'connection and try again.'),
      );

      if (config.useEmulator) {
        await _connectEmulators(app);
      }

      return FirebaseBootstrap._(config: config, app: app);
    } catch (e) {
      return FirebaseBootstrap.failed(
        config: config,
        reason: 'Firebase initialization failed: $e',
      );
    }
  }

  /// Resolves the [FirebaseApp] to use.
  ///
  /// Order matters:
  ///  1. Emulator mode → always the demo options (a real project must never
  ///     leak into an emulator run).
  ///  2. A `google-services.json` bundled in `android/app` already creates
  ///     the `[DEFAULT]` app natively at process start. Reuse it — calling
  ///     `initializeApp(options: ...)` on top of it throws
  ///     `core/duplicate-app` whenever the hand-built options disagree with
  ///     the bundled file, which is a classic "never gets past the launch
  ///     screen" failure.
  ///  3. No native config → explicit options from AppConfigValues.
  static Future<FirebaseApp> _initializeApp(FirebaseConfig config) async {
    if (!config.useEmulator) {
      try {
        if (Firebase.apps.isNotEmpty) return Firebase.app();
      } catch (_) {
        // Core not ready yet — fall through to a normal initializeApp().
      }
      try {
        return await Firebase.initializeApp();
      } catch (_) {
        // No native google-services.json (or it is invalid) — fall back to
        // the values compiled into the app.
      }
    }

    return Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: config.effectiveApiKey,
        projectId: config.effectiveProjectId,
        appId: config.effectiveAppId,
        messagingSenderId: config.effectiveMessagingSenderId,
      ),
    );
  }

  static String _missingConfigReason(FirebaseConfig config) {
    return config.useEmulator
        ? 'USE_FIREBASE_EMULATOR was set but initialization still failed.'
        : 'No Firebase configuration found.\n\n'
            'Either run with --dart-define=USE_FIREBASE_EMULATOR=true for local '
            'development, or provide FIREBASE_API_KEY, FIREBASE_PROJECT_ID and '
            'FIREBASE_APP_ID from your Firebase project (see mobile/README.md).';
  }

  static Future<void> _connectEmulators(FirebaseApp app) async {
    // Android emulators reach the host machine via 10.0.2.2; desktop and
    // physical devices on the same LAN can override with EMULATOR_HOST.
    const host = String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: kIsWeb ? '127.0.0.1' : '10.0.2.2',
    );
    try {
      // ignore: unawaited_futures
      FirebaseAuth.instanceFor(app: app).useAuthEmulator(host, 9099);
      // ignore: unawaited_futures
      FirebaseFirestore.instanceFor(app: app).useFirestoreEmulator(host, 8080);
    } catch (_) {
      // Connecting twice throws; ignore (hot restart).
    }
  }
}
