import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';

import '../../app.dart';
import '../../features/auth/screens/splash_lottie_screen.dart';
import '../../services/firebase/firebase_bootstrap.dart';
import '../../services/firebase/firebase_providers.dart';
import '../../services/notifications/drawer_notification_service.dart';
import '../../services/notifications/push_service.dart';
import '../../services/notifications/session_reminders.dart';
import '../config/firebase_config.dart';
import '../theme/app_theme.dart';
import 'config_required_screen.dart';

/// Owns application startup.
///
/// Why this exists: the previous `main()` awaited `Firebase.initializeApp()`
/// **before** `runApp()`, so the OS launch screen stayed up for the whole
/// initialization — up to the 12 s timeout on a bad network, and forever if
/// the native plugin never called back. From the user's point of view the app
/// was simply "stuck on the launch screen".
///
/// Now the first Flutter frame is painted immediately:
///  1. the native splash is dismissed on the first frame (single owner),
///  2. the Lottie reveal plays while Firebase initializes in parallel,
///  3. the router is only mounted once Firebase is ready — it therefore never
///     sees a half-initialized backend,
///  4. every failure path (timeout, bad config, plugin error) lands on an
///     actionable screen with a **Retry** button instead of a frozen splash.
class LaunchGate extends StatefulWidget {
  const LaunchGate({super.key});

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate> {
  /// Overall ceiling for startup. Firebase itself times out at 12 s; this
  /// guards against anything else (plugin channel never answering, a wedged
  /// platform thread).
  static const _startupBudget = Duration(seconds: 20);

  FirebaseBootstrap? _bootstrap;
  bool _revealDone = false;
  bool _nativeSplashRemoved = false;

  @override
  void initState() {
    super.initState();
    // Dismiss the OS launch screen as soon as this gate has painted — the
    // violet-to-violet handoff. Nothing else in the app calls this.
    WidgetsBinding.instance.addPostFrameCallback((_) => _removeNativeSplash());
    _start();
  }

  void _removeNativeSplash() {
    if (_nativeSplashRemoved) return;
    _nativeSplashRemoved = true;
    try {
      FlutterNativeSplash.remove();
    } catch (_) {
      // Already removed / unsupported platform — never fatal.
    }
  }

  Future<void> _start() async {
    final config = FirebaseConfig.fromEnvironment();
    FirebaseBootstrap result;
    try {
      result = await FirebaseBootstrap.initialize(config: config)
          .timeout(_startupBudget);
    } on TimeoutException {
      result = FirebaseBootstrap.failed(
        config: config,
        reason: 'Startup took too long (more than '
            '${_startupBudget.inSeconds} seconds). This usually means the '
            'device has no usable internet connection.',
      );
    } catch (e) {
      result = FirebaseBootstrap.failed(
        config: config,
        reason: 'Startup failed: $e',
      );
    }

    if (!mounted) return;
    // Publish the backend BEFORE the app mounts: every repository provider
    // reads it on first build.
    if (!result.failed) installFirebaseBootstrap(result);
    setState(() => _bootstrap = result);

    if (!result.failed) _startBackgroundServices(result);
  }

  /// Permission prompts, FCM registration and timezone setup. Deliberately
  /// deferred so they never compete with the first frames.
  void _startBackgroundServices(FirebaseBootstrap bootstrap) {
    Future.delayed(const Duration(seconds: 3), () {
      // Both are internally guarded; wrap anyway so a plugin failure can
      // never surface as an unhandled async error.
      unawaited(LocalReminders.init().catchError((_) {}));
      unawaited(DrawerNotificationService.init().catchError((_) {}));
      unawaited(PushService.init(bootstrap).catchError((_) {}));
    });
  }

  void _retry() {
    if (!mounted) return;
    resetFirebaseBootstrap();
    setState(() {
      _bootstrap = null;
      // Keep the reveal marked done: the gate must not wait for the animation
      // again before it can accept the retried result.
      _revealDone = true;
    });
    _start();
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = _bootstrap;

    // Splash: shown until BOTH the reveal has played and startup finished.
    if (bootstrap == null || !_revealDone) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: SplashLottieScreen(
          waiting: _revealDone && bootstrap == null,
          onFinished: () {
            if (mounted) setState(() => _revealDone = true);
          },
        ),
      );
    }

    if (bootstrap.failed) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: ConfigRequiredScreen(
          reason: bootstrap.failureReason ?? 'Unknown configuration issue.',
          onRetry: _retry,
        ),
      );
    }

    // Mount the real app in the SAME provider container as the gate. A nested
    // ProviderScope here would make Riverpod rebuild every provider that reads
    // the bootstrap (the router, all repositories) in a child container, which
    // trips its scoping assertion the moment the app builds.
    return const SkillSwapApp();
  }
}
