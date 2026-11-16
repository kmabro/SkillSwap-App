import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../services/repository_providers.dart';
import '../controllers/auth_controller.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  bool _checking = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    await ref.read(authControllerProvider.notifier).checkVerification();
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _resend() async {
    final ok =
        await ref.read(authControllerProvider.notifier).resendVerification();
    if (!mounted) return;
    final error =
        ref.read(authControllerProvider).error?.toString() ?? 'Failed to send.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Verification email sent — check your inbox (and spam folder).' : error)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authStateProvider).value?.email ?? 'your email';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify your email'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.mark_email_read_outlined,
                  size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'We sent a verification link to\n$email',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Tap the link in the email, then come back and press '
                '“I’ve verified”.',
                textAlign: TextAlign.center,
              ),
              if (ref.watch(authControllerProvider).hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    ref.watch(authControllerProvider).error.toString(),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('verify-check'),
                onPressed: _checking ? null : _check,
                icon: _checking
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: const Text('I’ve verified — continue'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _resend,
                child: const Text('Resend verification email'),
              ),
              TextButton(
                onPressed: () async {
                  await ref.read(authControllerProvider.notifier).logout();
                  if (context.mounted) context.go('/welcome');
                },
                child: const Text('Log out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
