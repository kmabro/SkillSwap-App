import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skillswap_mobile/features/auth/screens/login_screen.dart';
import 'package:skillswap_mobile/features/auth/screens/register_screen.dart';
import 'package:skillswap_mobile/services/repository_providers.dart';
import 'package:skillswap_mobile/services/repositories/settings_repository.dart';

import '../fakes/fake_repositories.dart';

Widget _wrap(Widget child, List<Override> overrides) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: child),
    );

void main() {
  late FakeAuthRepository auth;

  setUp(() {
    auth = FakeAuthRepository(
      accounts: {'existing@example.com': 'password123'},
    );
  });

  group('LoginScreen', () {
    testWidgets('empty fields blocked by validators', (tester) async {
      await tester.pumpWidget(
        _wrap(const LoginScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ]),
      );

      // Let the async controller finish initializing so the button enables.
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('login-submit')));
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pump();

      expect(find.text('Enter your email or username.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(auth.loginCalls, 0);
    });

    testWidgets('failed login surfaces the repository error',
        (tester) async {
      await tester.pumpWidget(
        _wrap(const LoginScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ]),
      );

      await tester.enterText(
          find.byKey(const Key('login-identifier')), 'existing@example.com');
      await tester.enterText(
          find.byKey(const Key('login-password')), 'wrong-password');
      await tester.tap(find.byKey(const Key('login-submit')));
      await tester.pump(); // begin async
      await tester.pump(const Duration(milliseconds: 100));

      expect(auth.loginCalls, 1);
      expect(find.textContaining('Invalid credentials'), findsOneWidget);
    });

    testWidgets('obscure toggle works', (tester) async {
      await tester.pumpWidget(
        _wrap(const LoginScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ]),
      );
      TextField fieldOf() =>
          tester.widget<TextField>(find.byType(TextField).last);
      expect(fieldOf().obscureText, isTrue);
      await tester.tap(find.byIcon(Icons.visibility_off));
      await tester.pump();
      expect(fieldOf().obscureText, isFalse);
    });

    testWidgets('continue-with-google surfaces the repository error',
        (tester) async {
      auth.failGoogleMessage =
          'Google sign-in failed. Check that this app\'s SHA-1 is registered.';
      await tester.pumpWidget(
        _wrap(const LoginScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
          googleSignInEnabledProvider.overrideWithValue(true),
        ]),
      );

      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue with Google'));
      await tester.tap(find.text('Continue with Google'));
      await tester.pump(); // begin async
      await tester.pump(const Duration(milliseconds: 100));

      expect(auth.googleCalls, 1);
      expect(find.textContaining('SHA-1'), findsOneWidget);
    });

    testWidgets('google button hidden when not configured', (tester) async {
      await tester.pumpWidget(
        _wrap(const LoginScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
          googleSignInEnabledProvider.overrideWithValue(false),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsNothing);
    });
  });

  group('RegisterScreen', () {
    Future<void> pumpRegister(WidgetTester tester) async {
      // The register form is taller than the default 800x600 test surface —
      // even fully scrolled the submit button's center sits below the fold,
      // so taps would silently miss. Use a taller surface for these tests.
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _wrap(const RegisterScreen(), [
          authRepositoryProvider.overrideWithValue(auth),
          settingsProvider.overrideWith(
              (ref) => Stream.value(PlatformSettings.defaults)),
        ]),
      );
    }

    Future<void> fill(
      WidgetTester tester, {
      String name = 'New User',
      String username = 'newuser',
      String email = 'new@example.com',
      String password = 'password123',
      String confirm = 'password123',
    }) async {
      await tester.enterText(find.byKey(const Key('register-name')), name);
      await tester.enterText(find.byKey(const Key('register-username')), username);
      await tester.enterText(find.byKey(const Key('register-email')), email);
      await tester.enterText(find.byKey(const Key('register-password')), password);
      await tester.enterText(find.byKey(const Key('register-confirm')), confirm);
    }

    testWidgets('invalid username shows the web-parity rule',
        (tester) async {
      await pumpRegister(tester);
      await fill(tester, username: 'BAD NAME');
      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pump();
      expect(
        find.textContaining('Username must be 3–30 characters'),
        findsOneWidget,
      );
      expect(auth.registerCalls, 0);
    });

    testWidgets('short password rejected', (tester) async {
      await pumpRegister(tester);
      await fill(tester, password: 'short', confirm: 'short');
      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pump();
      expect(find.textContaining('at least 8 characters'), findsOneWidget);
      expect(auth.registerCalls, 0);
    });

    testWidgets('password mismatch rejected', (tester) async {
      await pumpRegister(tester);
      await fill(tester, confirm: 'different99');
      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pump();
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(auth.registerCalls, 0);
    });

    testWidgets('duplicate email surfaces repository error',
        (tester) async {
      await pumpRegister(tester);
      await fill(tester, email: 'existing@example.com');
      await tester.ensureVisible(find.byKey(const Key('register-submit')));
      await tester.tap(find.byKey(const Key('register-submit')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(auth.registerCalls, 1);
      expect(find.textContaining('already exists'), findsOneWidget);
    });
  });
}
