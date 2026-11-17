import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failures.dart';
import '../../../services/repositories/settings_repository.dart';
import '../../../domain/logic/validators.dart';
import '../../../services/repository_providers.dart';

class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> register({
    required String name,
    required String username,
    required String email,
    required String password,
    required String confirmPassword,
  }) async {
    // Await the first settings snapshot (with a short timeout) so the
    // registration gate cannot be skipped while settings are still loading.
    PlatformSettings settings;
    try {
      settings = await ref
          .read(settingsProvider.future)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      settings = PlatformSettings.defaults;
    }
    if (!settings.allowNewRegistrations) {
      state = const AsyncError(
        'New registrations are currently closed.',
        StackTrace.empty,
      );
      return false;
    }
    final errors = [
      Validators.name(name),
      Validators.username(username),
      Validators.email(email),
      Validators.password(password),
      if (password != confirmPassword) 'Passwords do not match.',
    ].whereType<String>().toList();
    if (errors.isNotEmpty) {
      state = AsyncError(ValidationFailure(errors.first), StackTrace.empty);
      return false;
    }

    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).register(
            name: name,
            username: Validators.normalizeUsername(username),
            email: email,
            password: password,
          );
      state = const AsyncData(null);
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    } catch (e, st) {
      state = AsyncError(AuthFailure('$e'), st);
      return false;
    }
  }

  Future<bool> login({
    required String identifier,
    required String password,
  }) async {
    if (identifier.trim().isEmpty || password.isEmpty) {
      state = const AsyncError(
        ValidationFailure('Enter your email/username and password.'),
        StackTrace.empty,
      );
      return false;
    }
    state = const AsyncLoading();
    try {
      await ref
          .read(authRepositoryProvider)
          .login(identifier: identifier.trim(), password: password);
      state = const AsyncData(null);
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    } catch (e, st) {
      state = AsyncError(AuthFailure('$e'), st);
      return false;
    }
  }

  Future<bool> signInWithGoogle() async {
    state = const AsyncLoading();
    try {
      // The registration gate applies only to NEW Google users; existing
      // ones keep signing in even when registrations are closed.
      PlatformSettings settings;
      try {
        settings = await ref
            .read(settingsProvider.future)
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        settings = PlatformSettings.defaults;
      }
      await ref
          .read(authRepositoryProvider)
          .signInWithGoogle(allowNewUsers: settings.allowNewRegistrations);
      state = const AsyncData(null);
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    } catch (e, st) {
      state = AsyncError(AuthFailure('$e'), st);
      return false;
    }
  }

  /// Returns true when the email went out; on failure the reason lands in
  /// the controller state for the screen to display.
  Future<bool> resendVerification() async {
    try {
      await ref.read(authRepositoryProvider).resendVerificationEmail();
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    }
  }

  Future<void> checkVerification() async {
    try {
      final user =
          await ref.read(authRepositoryProvider).reloadAndReturnUser();
      // Auth state stream picks up the refreshed user automatically; if the
      // link was not tapped yet, say so instead of failing silently.
      if (!user.emailVerified) {
        state = const AsyncError(
          AuthFailure(
              'Still not verified — open the email and tap the link first, '
              'then try again.'),
          StackTrace.empty,
        );
      }
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    final error = Validators.email(email);
    if (error != null) {
      state = AsyncError(ValidationFailure(error), StackTrace.empty);
      return;
    }
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      state = const AsyncData(null);
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).changePassword(
            currentPassword: currentPassword,
            newPassword: newPassword,
          );
      state = const AsyncData(null);
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    } catch (e, st) {
      state = AsyncError(AuthFailure('$e'), st);
      return false;
    }
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
  }

  Future<bool> deleteAccount(String password) async {
    state = const AsyncLoading();
    try {
      await ref.read(authRepositoryProvider).deleteAccount(password: password);
      return true;
    } on Failure catch (e, st) {
      state = AsyncError(e, st);
      return false;
    }
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);
