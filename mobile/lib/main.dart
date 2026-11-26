import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/widgets/launch_gate.dart';

/// Entry point.
///
/// Startup is deliberately non-blocking: `runApp` is called on the first
/// synchronous tick and [LaunchGate] does the Firebase initialization while
/// the animated launch screen is already on screen. (Awaiting Firebase here
/// used to freeze the native splash for the whole init — the "stuck on the
/// launch screen" bug.)
///
/// Build-time configuration (all optional):
///  --dart-define=USE_FIREBASE_EMULATOR=true      -> use local Firebase Emulator Suite
///  --dart-define=FIREBASE_API_KEY=...            -> real Firebase project credentials
///  --dart-define=FIREBASE_PROJECT_ID=...
///  --dart-define=FIREBASE_APP_ID=...
///  --dart-define=FIREBASE_MESSAGING_SENDER_ID=...
///  --dart-define=CLOUDINARY_CLOUD_NAME=...       -> Cloudinary image uploads
///  --dart-define=CLOUDINARY_UPLOAD_PRESET=...    -> Cloudinary unsigned preset
///  --dart-define=ASSISTANT_API_BASE_URL=https://host  -> SkillSwap Flask /api/chat proxy
///
/// The returned future completes immediately: `main()` does no asynchronous
/// work any more (that is what used to freeze the launch screen), but keeping
/// the `Future` signature lets integration tests `await app_main.main()`.
Future<void> main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();

  // Keep the violet native launch screen visible until the first Flutter
  // frame is painted — no white flash, no gap. LaunchGate is the only owner
  // of the matching remove().
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Never let an uncaught exception leave a blank or frozen first frame:
  // report it and keep the app interactive.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('Uncaught Flutter error: ${details.exceptionAsString()}');
  };
  ErrorWidget.builder = (details) {
    debugPrint('Widget error: ${details.exceptionAsString()}');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          kReleaseMode
              ? 'Something went wrong. Please restart the app.'
              : 'An error occurred: ${details.exceptionAsString()}',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
          textAlign: TextAlign.center,
        ),
      ),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught platform error: $error');
    return true;
  };

  runApp(const ProviderScope(child: LaunchGate()));
}
