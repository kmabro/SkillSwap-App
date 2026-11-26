import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/aurora_background.dart';
import '../../../core/widgets/ui_kit.dart';
import '../widgets/auth_header.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../domain/logic/validators.dart';
import '../../../services/repository_providers.dart';
import '../controllers/auth_controller.dart';
import '../widgets/google_sign_in_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;

  // Live username availability: debounced probe against the usernames
  // collection. null = idle/unknown (no icon), true = free, false = taken.
  Timer? _usernameDebounce;
  bool? _usernameAvailable;
  bool _usernameChecking = false;
  String _lastProbed = '';

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _name.dispose();
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String value) {
    _usernameDebounce?.cancel();
    final normalized = value.trim().toLowerCase();
    final validShape = RegExp(r'^[a-z0-9_.]{3,30}$').hasMatch(normalized);
    setState(() {
      _usernameAvailable = null;
      _usernameChecking = false;
    });
    if (!validShape || normalized == _lastProbed) return;
    _usernameDebounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() {
        _usernameChecking = true;
        _lastProbed = normalized;
      });
      final available = await ref
          .read(authRepositoryProvider)
          .isUsernameAvailable(normalized);
      if (!mounted) return;
      setState(() {
        _usernameChecking = false;
        _usernameAvailable = available;
      });
    });
  }

  Widget? get _usernameSuffix {
    if (_usernameChecking) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_usernameAvailable == true) {
      return const Icon(Icons.check_circle,
          color: AppTheme.successColor, size: 20);
    }
    if (_usernameAvailable == false) {
      return const Icon(Icons.cancel, color: AppTheme.dangerColor, size: 20);
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(authControllerProvider.notifier).register(
          name: _name.text,
          username: _username.text,
          email: _email.text,
          password: _password.text,
          confirmPassword: _confirm.text,
        );
    if (ok && mounted) {
      Haptics.success();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Account created! Check your email to verify.')),
      );
      context.go('/verify-email');
    }
  }

  Future<void> _google() async {
    // Google accounts are email-verified by definition — no verify screen.
    final ok =
        await ref.read(authControllerProvider.notifier).signInWithGoogle();
    if (ok && mounted) {
      Haptics.success();
      // Let the auth-aware router decide /admin vs /home. Hard-coding /home
      // here sent the designated admin to the user side on Google sign-in.
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(authControllerProvider);
    final googleEnabled = ref.watch(googleSignInEnabledProvider);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: authAppBar(context),
      body: AuroraBackground(
        child: SafeArea(
          child: ListView(
            // extendBodyBehindAppBar lets the aurora run behind the
            // transparent bar; compensate with the toolbar height so the
            // header starts below it.
            padding: const EdgeInsets.fromLTRB(20, kToolbarHeight + 4, 20, 28),
            children: [
              const AuthHeader(
                icon: Icons.rocket_launch_rounded,
                title: 'Create your account',
                subtitle:
                    'Teach what you know, learn what you love — no money involved.',
              ),
              const SizedBox(height: 18),
              AppCard(
                elevated: true,
                padding: const EdgeInsets.all(18),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('register-name'),
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                        validator: Validators.name,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('register-username'),
                        controller: _username,
                        onChanged: _onUsernameChanged,
                        decoration: InputDecoration(
                          labelText: 'Username',
                          prefixIcon: const Icon(Icons.alternate_email),
                          suffixIcon: _usernameSuffix,
                        ),
                        validator: Validators.username,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('register-email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                        validator: Validators.email,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('register-password'),
                        controller: _password,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure
                                ? Icons.visibility_off
                                : Icons.visibility),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: Validators.password,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('register-confirm'),
                        controller: _confirm,
                        obscureText: _obscure,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                        validator: (v) => v != _password.text
                            ? 'Passwords do not match.'
                            : null,
                      ),
                      if (async.hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            async.error.toString(),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      const SizedBox(height: 16),
                      GradientButton(
                        key: const Key('register-submit'),
                        label: 'Create account',
                        onPressed: async.isLoading ? null : _submit,
                        isLoading: async.isLoading,
                      ),
                      const SizedBox(height: 12),
                      if (googleEnabled) ...[
                        const Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: Text('or'),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 12),
                        GoogleSignInButton(
                          onPressed: async.isLoading ? null : _google,
                        ),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('Already have an account?'),
                          TextButton(
                            onPressed: () => context.go('/login'),
                            child: const Text('Log in'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
