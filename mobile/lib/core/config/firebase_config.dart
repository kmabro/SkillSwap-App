import 'package:flutter/foundation.dart' show kIsWeb;

import 'app_config_values.dart';

/// Build-time Firebase configuration.
///
/// Values come from [AppConfigValues] (the one-time setup file — the normal
/// way) and can be overridden per-run with --dart-define flags if needed.
/// When [useEmulator] is set, demo placeholder options are used and all
/// services point at localhost emulators — no real Firebase project needed.
class FirebaseConfig {
  const FirebaseConfig({
    required this.useEmulator,
    this.apiKey,
    this.projectId,
    this.appId,
    this.messagingSenderId,
    this.assistantApiBaseUrl,
  });

  factory FirebaseConfig.fromEnvironment() => const FirebaseConfig(
        useEmulator: bool.hasEnvironment('USE_FIREBASE_EMULATOR') &&
            String.fromEnvironment('USE_FIREBASE_EMULATOR') != 'false',
        apiKey: String.fromEnvironment('FIREBASE_API_KEY',
            defaultValue: AppConfigValues.firebaseApiKey),
        projectId: String.fromEnvironment('FIREBASE_PROJECT_ID',
            defaultValue: AppConfigValues.firebaseProjectId),
        appId: String.fromEnvironment(
            'FIREBASE_APP_ID',
            defaultValue: kIsWeb && AppConfigValues.firebaseWebAppId != ''
                ? AppConfigValues.firebaseWebAppId
                : AppConfigValues.firebaseAppId),
        messagingSenderId: String.fromEnvironment(
            'FIREBASE_MESSAGING_SENDER_ID',
            defaultValue: AppConfigValues.firebaseMessagingSenderId),
        assistantApiBaseUrl: String.fromEnvironment(
            'ASSISTANT_API_BASE_URL',
            defaultValue: AppConfigValues.assistantApiBaseUrl),
      );

  final bool useEmulator;
  final String? apiKey;
  final String? projectId;
  final String? appId;
  final String? messagingSenderId;
  final String? assistantApiBaseUrl;

  bool get hasProjectCredentials =>
      apiKey != null &&
      apiKey!.isNotEmpty &&
      projectId != null &&
      projectId!.isNotEmpty &&
      appId != null &&
      appId!.isNotEmpty;

  /// Demo values are the documented pattern for running against the Firebase
  /// Emulator Suite without a real project (demo- prefix / placeholder ids).
  bool get canInitialize => useEmulator || hasProjectCredentials;

  String get effectiveProjectId =>
      useEmulator ? 'demo-skillswap' : (projectId ?? '');

  String get effectiveApiKey => useEmulator ? 'demo-api-key' : (apiKey ?? '');

  String get effectiveAppId => useEmulator ? 'demo-app-id' : (appId ?? '');

  String get effectiveMessagingSenderId =>
      useEmulator ? 'demo-sender-id' : (messagingSenderId ?? 'demo-sender-id');
}
