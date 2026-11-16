import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';

import 'package:skillswap_mobile/main.dart' as app_main;

/// End-to-end integration test against the Firebase Emulator Suite.
///
/// Prerequisites (documented in mobile/README.md §Integration tests):
///   1. Java 11+ installed (emulators need the JVM).
///   2. `npm i -g firebase-tools && firebase login` (once).
///   3. `firebase emulators:start --only auth,firestore,storage` from mobile/.
///   4. A running device target (Android emulator/device or desktop).
///
/// Run:
///   flutter test integration_test/app_flow_test.dart \
///     --dart-define=USE_FIREBASE_EMULATOR=true \
///     --dart-define=EMULATOR_HOST=127.0.0.1 \
///     -d <deviceId>
///
/// Strategy: the Auth emulator's identitytoolkit REST API pre-creates a
/// verified account (equivalent to clicking the verification email), and the
/// Firestore REST API seeds its profile document; the UI flow is then driven
/// exactly as a user would.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const host = String.fromEnvironment('EMULATOR_HOST', defaultValue: '127.0.0.1');
  const projectId = 'demo-skillswap';
  const authBase = 'http://$host:9099/identitytoolkit.googleapis.com/v1';
  const firestoreBase =
      'http://$host:8080/v1/projects/$projectId/databases/(default)/documents';

  testWidgets('register shows the email-verification gate', (tester) async {
    await app_main.main();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.byKey(const Key('register-name')), 'Gate User');
    await tester.enterText(
        find.byKey(const Key('register-username')), 'gateuser');
    await tester.enterText(
        find.byKey(const Key('register-email')), 'gate@example.com');
    await tester.enterText(
        find.byKey(const Key('register-password')), 'password123');
    await tester.enterText(
        find.byKey(const Key('register-confirm')), 'password123');
    await tester.tap(find.byKey(const Key('register-submit')));
    await tester.pumpAndSettle();

    // Unverified users are held at the verification screen (web OTP parity).
    expect(find.textContaining('Verify your email'), findsWidgets);
  });

  testWidgets('verified account logs in and reaches the home shell',
      (tester) async {
    // 1. Pre-create a verified auth account via the emulator REST API.
    final signUp = await http.post(
      Uri.parse('$authBase/accounts:signUp'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': 'flow@example.com',
        'password': 'password123',
        'emailVerified': true,
        'returnSecureToken': true,
      }),
    );
    expect(signUp.statusCode, 200, reason: signUp.body);
    final uid = jsonDecode(signUp.body)['localId'] as String;

    // 2. Seed the profile + username claim via the Firestore REST API.
    final profileRes = await http.patch(
      Uri.parse('$firestoreBase/users/$uid'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'fields': {
          'name': {'stringValue': 'Flow User'},
          'username': {'stringValue': 'flowuser'},
          'email': {'stringValue': 'flow@example.com'},
          'role': {'stringValue': 'user'},
          'isBlocked': {'booleanValue': false},
          'availability': {'booleanValue': true},
          'availabilityStatus': {'stringValue': 'Available'},
          'bio': {'stringValue': ''},
          'location': {'stringValue': ''},
          'showEmailOnProfile': {'booleanValue': false},
          'ratingSum': {'integerValue': '0'},
          'ratingCount': {'integerValue': '0'},
          'completedExchanges': {'integerValue': '0'},
          'receivedRequestCount': {'integerValue': '0'},
          'acceptedRequestCount': {'integerValue': '0'},
          'offeredCount': {'integerValue': '0'},
          'wantedCount': {'integerValue': '0'},
        },
      }),
    );
    expect(profileRes.statusCode, 200, reason: profileRes.body);
    await http.patch(
      Uri.parse('$firestoreBase/usernames/flowuser'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'fields': {
          'uid': {'stringValue': uid},
        },
      }),
    );

    // 3. Drive the real UI: welcome → login → home shell.
    await app_main.main();
    await tester.pumpAndSettle();

    // Sign out any previous session first (register test left one).
    final logoutFinder = find.text('Log out');
    if (logoutFinder.evaluate().isNotEmpty) {
      await tester.tap(logoutFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log in'));
      await tester.pumpAndSettle();
    }

    await tester.enterText(
        find.byKey(const Key('login-identifier')), 'flow@example.com');
    await tester.enterText(
        find.byKey(const Key('login-password')), 'password123');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget,
        reason: 'verified users land on the main shell');
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Messages'), findsOneWidget);
  });
}
