import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/config/app_config_values.dart';
import '../../../core/theme/app_theme.dart';

/// Short-lived "admin unlocked" state.
///
/// Deliberately in-memory only: a cold start (or a sign-out) always requires
/// the password again, so a stolen unlocked phone cannot reach moderation
/// tools. The admin area is the highest-value surface in the app — it can
/// block accounts, delete reviews and broadcast to every device.
class AdminSession {
  AdminSession._();

  static const unlockedFor = Duration(minutes: 30);
  static DateTime? _unlockedAt;
  static String? _uid;

  /// Overridable in tests so the 30-minute expiry can be verified without
  /// actually waiting half an hour.
  static DateTime Function() now = DateTime.now;

  /// Bumped on every lock/unlock. Without this the "Lock admin area" button
  /// only re-painted on the next 30-second timer tick (or not at all when
  /// go_router treated a same-route navigation as a no-op).
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static bool isUnlocked(String? uid) {
    if (uid == null || uid != _uid) return false;
    final at = _unlockedAt;
    if (at == null) return false;
    return now().difference(at) < unlockedFor;
  }

  static void unlock(String uid) {
    _uid = uid;
    _unlockedAt = now();
    revision.value++;
  }

  static void lock() {
    _uid = null;
    _unlockedAt = null;
    revision.value++;
  }

  static Duration get remaining {
    final at = _unlockedAt;
    if (at == null) return Duration.zero;
    final left = unlockedFor - now().difference(at);
    return left.isNegative ? Duration.zero : left;
  }
}

/// Wraps the whole `/admin` subtree.
///
/// Firebase MFA (SMS/TOTP) requires Identity Platform on a paid plan, so this
/// gate provides the piece that is always available and actually matters: a
/// **fresh password re-authentication** before moderation tools open, plus a
/// visible MFA status so admins know whether a second factor is enrolled.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key, required this.child});

  final Widget child;

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final _password = TextEditingController();
  final _focus = FocusNode();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  bool _mfaEnabled = false;
  Timer? _expiryCheck;

  @override
  void initState() {
    super.initState();
    // Re-lock on its own once the 30-minute window closes, even if the admin
    // never touches the screen again.
    _expiryCheck = Timer.periodic(const Duration(seconds: 30), (_) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (!mounted) return;
      if (uid != null && !AdminSession.isUnlocked(uid)) setState(() {});
    });
    // `enrolledFactors` is not exposed on MultiFactor in firebase_auth 5.x;
    // the factors have to be fetched.
    FirebaseAuth.instance.currentUser?.multiFactor.getEnrolledFactors().then(
      (factors) {
        if (mounted) setState(() => _mfaEnabled = factors.isNotEmpty);
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _expiryCheck?.cancel();
    _password.dispose();
    _focus.dispose();
    super.dispose();
  }

  User? get _user => FirebaseAuth.instance.currentUser;

  Future<void> _unlock() async {
    final user = _user;
    if (user == null || user.email == null) {
      setState(() => _error = 'You are not signed in.');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password to continue.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(
          email: user.email!,
          password: _password.text,
        ),
      );
      AdminSession.unlock(user.uid);
      if (mounted) setState(() => _busy = false);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (e.code) {
          'wrong-password' || 'invalid-credential' =>
            'That password is not correct.',
          'too-many-requests' =>
            'Too many attempts — wait a moment and try again.',
          _ => 'Could not verify: ${e.message ?? e.code}',
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not verify your session. Check your connection.';
      });
    }
  }

  /// Google-only admins have no password to re-enter, so re-authenticate
  /// with a fresh Google credential instead. Previously they were told to
  /// "sign out and back in", which could never unlock the admin area because
  /// signing back in with Google still leaves [hasPassword] false.
  Future<void> _unlockWithGoogle() async {
    final user = _user;
    if (user == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final googleSignIn = GoogleSignIn(
        scopes: const ['email'],
        serverClientId: AppConfigValues.googleServerClientId.isEmpty
            ? null
            : AppConfigValues.googleServerClientId,
      );
      final account =
          await googleSignIn.signInSilently() ?? await googleSignIn.signIn();
      if (account == null) {
        setState(() => _error = 'Google sign-in was cancelled.');
        return;
      }
      final tokens = await account.authentication;
      await user.reauthenticateWithCredential(
        GoogleAuthProvider.credential(
          idToken: tokens.idToken,
          accessToken: tokens.accessToken,
        ),
      );
      AdminSession.unlock(user.uid);
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = switch (e.code) {
          'too-many-requests' =>
            'Too many attempts — wait a moment and try again.',
          _ => 'Could not verify: ${e.message ?? e.code}',
        };
      });
    } catch (_) {
      setState(() =>
          _error = 'Could not verify your Google account. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild the moment AdminSession.lock()/unlock() is called, so the
    // lock button and the 30-minute timer take effect immediately.
    return ValueListenableBuilder<int>(
      valueListenable: AdminSession.revision,
      builder: (context, _, __) {
        final user = _user;
        if (user != null && AdminSession.isUnlocked(user.uid)) {
          return widget.child;
        }
        return _LockScreen(
          busy: _busy,
          error: _error,
          obscure: _obscure,
          controller: _password,
          focus: _focus,
          hasPassword:
              user?.providerData.any((p) => p.providerId == 'password') ??
                  false,
          email: user?.email,
          mfaEnabled: _mfaEnabled,
          onToggleObscure: () => setState(() => _obscure = !_obscure),
          onUnlock: _unlock,
          onUnlockGoogle: _unlockWithGoogle,
          onSignOut: () async {
            AdminSession.lock();
            await FirebaseAuth.instance.signOut();
          },
        );
      },
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.busy,
    required this.error,
    required this.obscure,
    required this.controller,
    required this.focus,
    required this.hasPassword,
    required this.email,
    required this.mfaEnabled,
    required this.onToggleObscure,
    required this.onUnlock,
    required this.onUnlockGoogle,
    required this.onSignOut,
  });

  final bool busy;
  final String? error;
  final bool obscure;
  final TextEditingController controller;
  final FocusNode focus;
  final bool hasPassword;
  final String? email;
  final bool mfaEnabled;
  final VoidCallback onToggleObscure;
  final VoidCallback onUnlock;
  final VoidCallback onUnlockGoogle;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
            decoration: const BoxDecoration(
              gradient: AppGradients.brandDeep,
              borderRadius:
                  BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.admin_panel_settings_rounded,
                        color: Colors.white, size: 30),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Admin area locked',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Moderation tools can block accounts, remove reviews and '
                    'message every user. Confirm it is you before they open.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: Colors.black.withValues(alpha: 0.06)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined,
                            size: 18, color: AppTheme.primaryColor),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(email ?? 'Signed-in account',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              Text(
                                mfaEnabled
                                    ? 'Two-factor authentication is on'
                                    : 'Two-factor authentication is off',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: mfaEnabled
                                      ? const Color(0xFF2E9E5B)
                                      : Colors.orange.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (!hasPassword) ...[
                    Text(
                      'This account signs in with Google. Confirm with your '
                      'Google account to unlock moderation tools.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: busy ? null : onUnlockGoogle,
                      icon: const Icon(Icons.lock_open, size: 18),
                      label: const Text('Confirm with Google'),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: busy ? null : onSignOut,
                      icon: const Icon(Icons.logout, size: 16),
                      label: const Text('Sign out instead'),
                    ),
                  ] else ...[
                    TextField(
                      controller: controller,
                      focusNode: focus,
                      obscureText: obscure,
                      enabled: !busy,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => busy ? null : onUnlock(),
                      decoration: InputDecoration(
                        labelText: 'Your password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: onToggleObscure,
                          icon: Icon(obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.error_outline,
                              size: 15, color: theme.colorScheme.error),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(error!,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    color: theme.colorScheme.error)),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: busy ? null : onUnlock,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: busy
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Unlock admin area',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: busy ? null : onSignOut,
                      icon: const Icon(Icons.logout, size: 16),
                      label: const Text('Sign out instead'),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Icon(Icons.timer_outlined,
                          size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Unlocks for ${AdminSession.unlockedFor.inMinutes} '
                          'minutes, then locks again automatically.',
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline "lock now" affordance for the admin dashboard app bar.
class AdminLockButton extends StatelessWidget {
  const AdminLockButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Lock admin area',
      icon: const Icon(Icons.lock_outline),
      onPressed: () {
        HapticFeedback.selectionClick();
        AdminSession.lock();
        // Leave the admin subtree so the lock screen is what you see next.
        context.go('/admin');
      },
    );
  }
}
