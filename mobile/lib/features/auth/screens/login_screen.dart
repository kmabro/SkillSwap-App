import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/haptics.dart';
import '../../../core/widgets/aurora_background.dart';
import '../../../core/widgets/ui_kit.dart';
import '../widgets/auth_header.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../services/repository_providers.dart';
import '../controllers/auth_controller.dart';
import '../widgets/google_sign_in_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(authControllerProvider.notifier).login(
          identifier: _identifier.text,
          password: _password.text,
        );
    if (ok && mounted) {
      Haptics.success();
      // Let the router's auth-aware redirect choose the destination:
      // /admin for the designated admin, /verify-email when unverified,
      // /home otherwise. Hard-coding /home here caused a visible user-side
      // flash before the admin got bounced back to the admin area.
    }
  }

  Future<void> _google() async {
    final ok =
        await ref.read(authControllerProvider.notifier).signInWithGoogle();
    if (ok && mounted) Haptics.success();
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
                icon: Icons.waving_hand_rounded,
                title: 'Welcome back',
                subtitle:
                    'Log in to pick up your exchanges where you left off.',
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
                        key: const Key('login-identifier'),
                        controller: _identifier,
                        decoration: const InputDecoration(
                          labelText: 'Email or username',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        textInputAction: TextInputAction.next,
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? 'Enter your email or username.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('login-password'),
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
                        onFieldSubmitted: (_) => _submit(),
                        validator: (v) =>
                            (v ?? '').isEmpty ? 'Enter your password.' : null,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.push('/forgot-password'),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                      if (async.hasError)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            async.error.toString(),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      GradientButton(
                        key: const Key('login-submit'),
                        label: 'Log in',
                        onPressed: async.isLoading ? null : _submit,
                        isLoading: async.isLoading,
                      ),
                      const SizedBox(height: 16),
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
                        const SizedBox(height: 16),
                        GoogleSignInButton(
                          onPressed: async.isLoading ? null : _google,
                        ),
                        const SizedBox(height: 16),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('New to SkillSwap?'),
                          TextButton(
                            onPressed: () => context.go('/register'),
                            child: const Text('Create an account'),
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
