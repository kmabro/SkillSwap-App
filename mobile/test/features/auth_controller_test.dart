import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/features/auth/controllers/auth_controller.dart';
import 'package:skillswap_mobile/services/repository_providers.dart';
import 'package:skillswap_mobile/services/repositories/auth_repository.dart';
import 'package:skillswap_mobile/services/repositories/settings_repository.dart';

import '../fakes/fake_repositories.dart';

void main() {
  late ProviderContainer container;
  late FakeAuthRepository auth;
  late AuthController controller;

  setUp(() {
    auth = FakeAuthRepository(
      accounts: {'existing@example.com': 'password123'},
      verifiedEmails: {'existing@example.com'},
    );
    container = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      settingsProvider
          .overrideWith((ref) => Stream.value(PlatformSettings.defaults)),
    ]);
    controller = container.read(authControllerProvider.notifier);
    addTearDown(container.dispose);
  });

  group('register', () {
    test('valid input registers and sends verification email', () async {
      final ok = await controller.register(
        name: 'New User',
        username: 'newuser',
        email: 'new@example.com',
        password: 'password123',
        confirmPassword: 'password123',
      );
      expect(ok, isTrue);
      expect(auth.registerCalls, 1);
      expect(auth.lastVerificationEmail, 'new@example.com');
      expect(container.read(authControllerProvider).hasError, isFalse);
    });

    test('password mismatch rejected before hitting the repository',
        () async {
      final ok = await controller.register(
        name: 'New User',
        username: 'newuser',
        email: 'new@example.com',
        password: 'password123',
        confirmPassword: 'different99',
      );
      expect(ok, isFalse);
      expect(auth.registerCalls, 0);
      expect(
        container.read(authControllerProvider).error.toString(),
        contains('Passwords do not match'),
      );
    });

    test('invalid username rejected (web username rules)', () async {
      final ok = await controller.register(
        name: 'New User',
        username: 'INVALID NAME',
        email: 'new@example.com',
        password: 'password123',
        confirmPassword: 'password123',
      );
      expect(ok, isFalse);
      expect(auth.registerCalls, 0);
    });

    test('repository failure surfaces as error state', () async {
      auth.failRegisterMessage = 'An account with this email already exists.';
      final ok = await controller.register(
        name: 'Dup',
        username: 'dup',
        email: 'existing@example.com',
        password: 'password123',
        confirmPassword: 'password123',
      );
      expect(ok, isFalse);
      expect(
        container.read(authControllerProvider).error.toString(),
        contains('already exists'),
      );
    });

    test('closed registrations are refused (platform settings)', () async {
      final closed = ProviderContainer(overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        settingsProvider.overrideWith((ref) => Stream.value(
            const PlatformSettings(allowNewRegistrations: false))),
      ]);
      addTearDown(closed.dispose);
      final ok = await closed
          .read(authControllerProvider.notifier)
          .register(
            name: 'Nobody',
            username: 'nobody',
            email: 'nobody@example.com',
            password: 'password123',
            confirmPassword: 'password123',
          );
      expect(ok, isFalse);
      expect(auth.registerCalls, 0);
    });
  });

  group('login', () {
    test('valid credentials succeed', () async {
      final ok = await controller.login(
          identifier: 'existing@example.com', password: 'password123');
      expect(ok, isTrue);
      expect(auth.loginCalls, 1);
    });

    test('empty fields rejected', () async {
      final ok = await controller.login(identifier: ' ', password: '');
      expect(ok, isFalse);
      expect(auth.loginCalls, 0);
    });

    test('wrong password shows the mapped error', () async {
      final ok = await controller.login(
          identifier: 'existing@example.com', password: 'wrong');
      expect(ok, isFalse);
      expect(
        container.read(authControllerProvider).error.toString(),
        contains('Invalid credentials'),
      );
    });

    test('blocked account refused', () async {
      auth.blockedEmails.add('existing@example.com');
      final ok = await controller.login(
          identifier: 'existing@example.com', password: 'password123');
      expect(ok, isFalse);
      expect(
        container.read(authControllerProvider).error.toString(),
        contains('blocked'),
      );
    });
  });

  group('password reset', () {
    test('invalid email rejected locally', () async {
      await controller.sendPasswordReset('not-an-email');
      expect(auth.lastPasswordResetEmail, isNull);
    });

    test('valid email forwards to the repository', () async {
      await controller.sendPasswordReset('Existing@Example.com');
      expect(auth.lastPasswordResetEmail, 'existing@example.com');
    });
  });

  group('account deletion', () {
    test('wrong password rejected', () async {
      auth.currentUser = const AppAuthUser(
          uid: 'u', email: 'existing@example.com', emailVerified: true);
      final ok = await controller.deleteAccount('nope');
      expect(ok, isFalse);
      expect(auth.accounts, contains('existing@example.com'));
    });

    test('correct password deletes the account', () async {
      auth.currentUser = const AppAuthUser(
          uid: 'u', email: 'existing@example.com', emailVerified: true);
      final ok = await controller.deleteAccount('password123');
      expect(ok, isTrue);
      expect(auth.accounts, isNot(contains('existing@example.com')));
      expect(auth.currentUser, isNull);
    });
  });
}
