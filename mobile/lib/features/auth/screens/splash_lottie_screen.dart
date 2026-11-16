import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

/// Animated launch screen (same deep violet as the native splash): plays the
/// SkillSwap logo-reveal Lottie once at 2x (≈1.5 s), then hands off.
///
/// Two modes:
///  * **Launch gate mode** ([onFinished] provided): the widget calls back
///    instead of navigating. Used by `LaunchGate`, which keeps this screen on
///    screen while Firebase initialises and only then mounts the router — so
///    a slow/failed Firebase init can never freeze the app on a splash.
///  * **Route mode** (no callback): falls back to `context.go('/welcome')`,
///    keeping `/splash` usable as a deep link.
class SplashLottieScreen extends StatefulWidget {
  const SplashLottieScreen({
    super.key,
    this.onFinished,
    this.waiting = false,
  });

  /// Called once the reveal has played and the fade-out started. When null
  /// the screen navigates to `/welcome` (router mode).
  final VoidCallback? onFinished;

  /// Shows a small progress indicator under the logo — set by the launch gate
  /// while startup work (Firebase init) is still in flight.
  final bool waiting;

  @override
  State<SplashLottieScreen> createState() => _SplashLottieScreenState();
}

class _SplashLottieScreenState extends State<SplashLottieScreen>
    with TickerProviderStateMixin {
  static const _violet = Color(0xFF21102F);
  static const _speed = 2.0; // 3 s reveal → ~1.5 s

  late final AnimationController _lottieController =
      AnimationController(vsync: this);
  late final AnimationController _fade =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  bool _finished = false;
  Timer? _safetyTimer;

  @override
  void initState() {
    super.initState();
    // Hard ceiling: never trap the user if the animation misbehaves (a
    // corrupt Lottie file, a dropped onLoaded callback, a stalled decoder).
    _safetyTimer = Timer(const Duration(seconds: 5), _finish);
  }

  void _onLoaded(LottieComposition composition) {
    // Play the reveal at 2x: ~3 s composition → ~1.5 s on screen.
    _lottieController.duration = Duration(
        microseconds:
            (composition.duration.inMicroseconds / _speed).round());
    _lottieController.addStatusListener((status) {
      if (status == AnimationStatus.completed) _finish();
    });
    _lottieController.forward();
  }

  Future<void> _finish() async {
    if (_finished || !mounted) return;
    _finished = true;
    _safetyTimer?.cancel();
    // Fade out, then hand off. The fade is best-effort: a disposed ticker
    // (hot restart / route change) must never strand the caller.
    try {
      await _fade.forward();
    } catch (_) {}
    if (!mounted) return;
    final onFinished = widget.onFinished;
    if (onFinished != null) {
      onFinished();
      return;
    }
    if (context.mounted) context.go('/welcome');
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _lottieController.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: _violet,
        body: FadeTransition(
          opacity: ReverseAnimation(_fade),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Lottie.asset(
                  'assets/animations/skillswap_logo_reveal.json',
                  controller: _lottieController,
                  onLoaded: _onLoaded,
                  errorBuilder: (_, __, ___) {
                    // Corrupt/missing animation — never block startup.
                    scheduleMicrotask(_finish);
                    return Image.asset(
                      'assets/images/skillswap-logo-no-bg.png',
                      height: 140,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    );
                  },
                ),
                // Only built when startup work outlives the animation, so a
                // normally-launched app has no ticker running behind the UI.
                if (widget.waiting)
                  const Padding(
                    padding: EdgeInsets.only(top: 28),
                    child: SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(Colors.white70),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
