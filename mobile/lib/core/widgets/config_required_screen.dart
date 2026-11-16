import 'package:flutter/material.dart';

/// Rendered when startup could not reach Firebase (missing config, timeout,
/// network down). Explains exactly what happened and offers a retry — never
/// pretends to work, and never leaves the user on a dead splash screen.
class ConfigRequiredScreen extends StatelessWidget {
  const ConfigRequiredScreen({
    super.key,
    required this.reason,
    this.onRetry,
  });

  final String reason;

  /// Re-runs startup. When null the button is hidden.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off, size: 64, color: scheme.primary),
                const SizedBox(height: 16),
                Text('SkillSwap could not start',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                Text(reason, textAlign: TextAlign.center),
                if (onRetry != null) ...[
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'If this keeps happening, check your internet connection '
                    'and reopen the app.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
