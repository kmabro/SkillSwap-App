import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/config/app_config_values.dart';
import '../../core/errors/failures.dart';
import '../../domain/models/user_profile.dart';
import '../email/email_service.dart';
import '../firebase/firebase_bootstrap.dart';

/// Firebase-auth user snapshot relevant to the app shell.
class AppAuthUser {
  const AppAuthUser({required this.uid, required this.email, required this.emailVerified});

  final String uid;
  final String email;
  final bool emailVerified;
}

abstract class AuthRepository {
  Stream<AppAuthUser?> authStateChanges();
  Stream<AppAuthUser?> userChanges();
  AppAuthUser? get currentUser;
  bool get isConfigured;

  Future<AppAuthUser> register({
    required String name,
    required String username,
    required String email,
    required String password,
  });

  Future<void> resendVerificationEmail();
  Future<AppAuthUser> reloadAndReturnUser();
  Future<AppAuthUser> login({required String identifier, required String password});
  Future<AppAuthUser> signInWithGoogle({bool allowNewUsers = true});
  Future<void> logout();
  Future<void> sendPasswordReset(String email);
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<void> deleteAccount({required String password});

  /// Live username-availability probe for the register form. Returns null
  /// when the claim could not be checked (offline / rules) so the UI can
  /// stay silent instead of wrongly blocking submission.
  Future<bool?> isUsernameAvailable(String username);
}

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._bootstrap, {EmailService? emailService})
      : _emailService = emailService;

  final FirebaseBootstrap _bootstrap;
  EmailService? _emailService;

  FirebaseAuth get _auth => _bootstrap.auth;
  FirebaseFirestore get _db => _bootstrap.firestore;

  /// Lifecycle emails (welcome / account deleted). Lazily built so tests and
  /// unconfigured builds pay nothing; sendLifecycleEmail is a no-op when the
  /// proxy is not configured.
  EmailService get _emails => _emailService ??= EmailService();

  @override
  bool get isConfigured => true;

  @override
  Stream<AppAuthUser?> authStateChanges() {
    return _auth.authStateChanges().map((u) => u == null ? null : _map(u));
  }

  @override
  Stream<AppAuthUser?> userChanges() {
    // Emits on sign-in/out AND in-place updates (e.g. emailVerified flips
    // after user.reload() following the verification link).
    return _auth.userChanges().map((u) => u == null ? null : _map(u));
  }

  @override
  AppAuthUser? get currentUser {
    final u = _auth.currentUser;
    return u == null ? null : _map(u);
  }

  AppAuthUser _map(User u) =>
      AppAuthUser(uid: u.uid, email: u.email ?? '', emailVerified: u.emailVerified);

  Failure _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return const AuthFailure('Enter a valid email address.');
      case 'email-already-in-use':
        return const AuthFailure('An account with this email already exists.');
      case 'weak-password':
        return const AuthFailure(
            'Password is too weak — use at least 8 characters.');
      case 'user-not-found':
      case 'invalid-credential':
      case 'wrong-password':
        return const AuthFailure('Invalid credentials. Check and try again.');
      case 'too-many-requests':
        return const AuthFailure('Too many attempts. Please wait and try again.');
      case 'invalid-login-credentials':
        return const AuthFailure('Invalid credentials. Check and try again.');
      case 'account-exists-with-different-credential':
        return const AuthFailure(
            'An account with this email already exists — sign in with your '
            'password instead, then link Google from Profile.');
      default:
        return AuthFailure('Authentication failed: ${e.message}');
    }
  }

  @override
  Future<AppAuthUser> register({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    try {
      final lowerUsername = username.toLowerCase();
      final lowerEmail = email.trim().toLowerCase();

      // Pre-checks (rules also enforce, but fail early with better messages).
      // Email duplication is NOT pre-checked here: it requires a bulk query
      // that rules rightly deny to signed-out callers — Firebase Auth
      // itself rejects duplicate emails with 'email-already-in-use'.
      final usernameClaim = await _db.collection('usernames').doc(lowerUsername).get();
      if (usernameClaim.exists) {
        throw const ConflictFailure('That username is already taken.');
      }

      final cred = await _auth.createUserWithEmailAndPassword(
          email: lowerEmail, password: password);
      final uid = cred.user!.uid;

      try {
        final profile = UserProfile(
          uid: uid,
          name: name.trim(),
          username: lowerUsername,
          email: lowerEmail,
          createdAt: DateTime.now(),
          lastSeenAt: DateTime.now(),
        );
        final batch = _db.batch();
        batch.set(_db.collection('users').doc(uid), {
          ...profile.toFirestore(),
          'createdAt': FieldValue.serverTimestamp(),
          'lastSeenAt': FieldValue.serverTimestamp(),
        });
        batch.set(_db.collection('usernames').doc(lowerUsername), {'uid': uid});
        await batch.commit();
      } catch (e) {
        // Roll back the auth user so a failed profile write doesn't leave
        // an orphaned login.
        try {
          await cred.user!.delete();
        } catch (_) {}
        rethrow;
      }

      await cred.user!.sendEmailVerification();
      // Welcome email (best-effort; silent no-op unless the email proxy is
      // configured — Firebase's own verification email always goes out).
      _emails.sendLifecycleEmail(
        to: lowerEmail,
        template: 'welcome',
        name: name.trim(),
        username: lowerUsername,
      );
      return _map(cred.user!);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    } on Failure {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        throw AuthFailure('Registration failed: $e');
      }
      throw const AuthFailure('Registration failed. Please try again.');
    }
  }

  @override
  Future<void> resendVerificationEmail() async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('You are not signed in.');
    if (user.emailVerified) return;
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') {
        throw const AuthFailure(
            'Verification email sent recently — check your inbox.');
      }
      throw _mapAuthError(e);
    }
  }

  @override
  Future<AppAuthUser> reloadAndReturnUser() async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('You are not signed in.');
    await user.reload();
    return _map(_auth.currentUser!);
  }

  @override
  Future<AppAuthUser> login({
    required String identifier,
    required String password,
  }) async {
    try {
      final ident = identifier.trim();
      String email;
      if (ident.contains('@')) {
        email = ident.toLowerCase();
      } else {
        // Login by username: resolve via the claims collection.
        final claim =
            await _db.collection('usernames').doc(ident.toLowerCase()).get();
        if (!claim.exists) {
          throw const AuthFailure('Invalid credentials. Check and try again.');
        }
        final uid = (claim.data()!['uid'] as String?) ?? '';
        final profileDoc = await _db.collection('users').doc(uid).get();
        email = (profileDoc.data()?['email'] as String?) ?? '';
        if (email.isEmpty) {
          throw const AuthFailure('Invalid credentials. Check and try again.');
        }
      }

      final cred =
          await _auth.signInWithEmailAndPassword(email: email, password: password);
      final uid = cred.user!.uid;

      // Blocked users are refused at the door (web parity).
      final profileDoc = await _db.collection('users').doc(uid).get();
      if (profileDoc.exists && profileDoc.data()?['isBlocked'] == true) {
        await _auth.signOut();
        throw const AuthFailure(
            'Your account has been blocked. Contact support.');
      }
      // set+merge so accounts whose profile doc is missing still log in.
      await _db.collection('users').doc(uid).set({
        'lastSeenAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      return _map(cred.user!);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    } on Failure {
      rethrow;
    } catch (e) {
      if (kDebugMode) {
        return Future.error(AuthFailure('Login failed: $e'));
      }
      return Future.error(const AuthFailure('Login failed.'));
    }
  }

  @override
  Future<AppAuthUser> signInWithGoogle({bool allowNewUsers = true}) async {
    try {
      const serverClientId = String.fromEnvironment(
        'GOOGLE_SERVER_CLIENT_ID',
        defaultValue: AppConfigValues.googleServerClientId,
      );
      final googleSignIn = GoogleSignIn(
        clientId: kIsWeb ? serverClientId : null,
        serverClientId: serverClientId,
      );
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        throw const AuthFailure('Google sign-in was cancelled.');
      }
      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null) {
        throw const AuthFailure(
            'Google sign-in failed. Check that this app\'s SHA-1 fingerprint '
            'is registered in Firebase Console → Project settings.');
      }
      final cred = await _auth.signInWithCredential(
        GoogleAuthProvider.credential(
          idToken: idToken,
          accessToken: googleAuth.accessToken,
        ),
      );
      final uid = cred.user!.uid;
      final email = (cred.user!.email ?? googleUser.email).toLowerCase();

      final profileSnap = await _db.collection('users').doc(uid).get();
      if (profileSnap.exists && profileSnap.data()?['isBlocked'] == true) {
        await _auth.signOut();
        await googleSignIn.signOut();
        throw const AuthFailure(
            'Your account has been blocked. Contact support.');
      }

      if (!profileSnap.exists) {
        // First Google sign-in: create the profile + claim a username.
        if (!allowNewUsers) {
          await _auth.signOut();
          await googleSignIn.signOut();
          throw const AuthFailure('New registrations are currently closed.');
        }
        final username = await _pickAvailableUsername(email);
        final profile = UserProfile(
          uid: uid,
          name: (googleUser.displayName ?? email.split('@').first).trim(),
          username: username,
          email: email,
          photoUrl: googleUser.photoUrl,
          createdAt: DateTime.now(),
          lastSeenAt: DateTime.now(),
        );
        final batch = _db.batch();
        batch.set(_db.collection('users').doc(uid), {
          ...profile.toFirestore(),
          'createdAt': FieldValue.serverTimestamp(),
          'lastSeenAt': FieldValue.serverTimestamp(),
        });
        batch.set(_db.collection('usernames').doc(username), {'uid': uid});
        try {
          await batch.commit();
        } catch (e) {
          // Leave no half-registered account behind.
          try {
            await cred.user!.delete();
          } catch (_) {}
          rethrow;
        }
      } else {
        await _db.collection('users').doc(uid).set({
          'lastSeenAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      return _map(cred.user!);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    } on Failure {
      rethrow;
    } catch (e) {
      final errStr = e.toString();
      if (errStr.contains('10') || errStr.contains('12500')) {
        throw const AuthFailure(
            'Google Sign-In configuration error: Ensure this app\'s SHA-1 fingerprint '
            'is added to Firebase Console under Project Settings -> Android App.');
      }
      throw AuthFailure('Google sign-in failed: $e');
    }
  }

  /// Derives a valid username from the Google email local-part and claims
  /// the first free variant (base, then base_<4 random digits>).
  Future<String> _pickAvailableUsername(String email) async {
    final localPart = email.split('@').first.toLowerCase();
    var base =
        localPart.replaceAll(RegExp(r'[^a-z0-9_.]'), '').replaceAll(
              RegExp(r'^[_.]+|[_.]+$'),
              '',
            );
    if (base.length < 3) base = 'user';
    if (base.length > 25) base = base.substring(0, 25); // leave suffix room

    var candidate = base;
    final random = Random();
    for (var attempt = 0; attempt < 10; attempt++) {
      final claim =
          await _db.collection('usernames').doc(candidate).get();
      if (!claim.exists) return candidate;
      candidate = '${base}_${random.nextInt(9000) + 1000}';
    }
    throw const ConflictFailure(
        'Could not reserve a username for your account — try again.');
  }

  @override
  Future<void> logout() async {
    await _auth.signOut();
  }

  @override
  Future<bool?> isUsernameAvailable(String username) async {
    final normalized = username.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9_.]{3,30}$').hasMatch(normalized)) return null;
    try {
      final claim =
          await _db.collection('usernames').doc(normalized).get();
      return !claim.exists;
    } catch (_) {
      return null; // unavailable to check — never block on a probe failure
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw const AuthFailure('You are not signed in.');
    }
    try {
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    }
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw const AuthFailure('You are not signed in.');
    }
    try {
      final cred = EmailAuthProvider.credential(
          email: user.email!, password: password);
      await user.reauthenticateWithCredential(cred);

      final db = _db;
      final uid = user.uid;
      final profileSnap = await db.collection('users').doc(uid).get();
      final username = profileSnap.data()?['username'] as String? ?? '';

      // Cascade delete (web parity: skills links, requests, reviews, messages,
      // notifications, reports, blocks). Conversations are left in place;
      // the rules keep orphaned conversations private to the other party.
      // Every cascade query is independent — one parallel wave, then chunked
      // batch commits.
      final snaps = await Future.wait([
        db.collection('userSkills').where('uid', isEqualTo: uid).get(),
        db.collection('exchangeRequests').where('senderUid', isEqualTo: uid).get(),
        db.collection('exchangeRequests').where('receiverUid', isEqualTo: uid).get(),
        db.collection('notifications').where('uid', isEqualTo: uid).get(),
        db.collection('reports').where('reporterUid', isEqualTo: uid).get(),
        db.collection('blocks').where('blockerUid', isEqualTo: uid).get(),
      ]);

      // Collect every doomed document, then commit deletes in batch-sized
      // chunks (Firestore caps a batch at 500 operations — long-lived users
      // with many requests/messages would otherwise fail to delete).
      final refs = <DocumentReference<Map<String, dynamic>>>[
        for (final snap in snaps) ...snap.docs.map((d) => d.reference),
      ];
      final requestIds = <String>{
        ...snaps[1].docs.map((d) => d.id),
        ...snaps[2].docs.map((d) => d.id),
      };
      final reviewSnaps = await Future.wait([
        for (final requestId in requestIds)
          db
              .collection('reviews')
              .where('exchangeRequestId', isEqualTo: requestId)
              .get(),
      ]);
      refs.addAll([
        for (final snap in reviewSnaps) ...snap.docs.map((d) => d.reference),
      ]);

      const chunkLimit = 450;
      for (var i = 0; i < refs.length; i += chunkLimit) {
        final batch = db.batch();
        for (final ref in refs.sublist(i, (i + chunkLimit).clamp(0, refs.length))) {
          batch.delete(ref);
        }
        await batch.commit();
      }
      final finalBatch = db.batch();
      if (username.isNotEmpty) {
        finalBatch.delete(db.collection('usernames').doc(username));
      }
      finalBatch.delete(db.collection('users').doc(uid));
      await finalBatch.commit();

      await user.delete();
      // Goodbye email (best-effort; silent no-op unless the proxy is set up).
      _emails.sendLifecycleEmail(
        to: user.email!,
        template: 'account_deleted',
        name: profileSnap.data()?['name'] as String? ?? 'there',
      );
    } on FirebaseAuthException catch (e) {
      throw _mapAuthError(e);
    }
  }
}
