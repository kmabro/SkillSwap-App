import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_bootstrap.dart';

/// The resolved backend for this process.
///
/// [LaunchGate] installs it exactly once, right before the first widget that
/// needs a repository is built.
///
/// Why a plain holder instead of `ProviderScope(overrides: …)` inside the
/// gate: a nested scope makes Riverpod re-create every provider that depends
/// on the override, and any provider already built in the root container then
/// trips the assertion
/// "Tried to read … from a place where one of its dependencies were overridden
/// but the provider is not". One container, one truth.
FirebaseBootstrap? _installed;

/// Called by [LaunchGate] once Firebase is ready.
void installFirebaseBootstrap(FirebaseBootstrap bootstrap) {
  _installed = bootstrap;
}

/// Clears the holder (tests, or a retry after a failed start).
void resetFirebaseBootstrap() {
  _installed = null;
}

/// The app's Firebase handle. Safe to read from any provider once the launch
/// gate has mounted the router.
final firebaseBootstrapProvider = Provider<FirebaseBootstrap>((ref) {
  final bootstrap = _installed;
  if (bootstrap == null) {
    throw UnimplementedError(
      'firebaseBootstrapProvider was read before startup finished — '
      'LaunchGate must install the bootstrap before building the app.',
    );
  }
  return bootstrap;
});
