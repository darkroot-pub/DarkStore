import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'push_service.dart';
import 'suspension_gate.dart';
import 'device_guard_service.dart';
import 'user_service.dart';
import '../session/session_store.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Web client ID (client_type: 3) from google-services.json — required so
  /// GoogleSignIn returns a non-null idToken for Firebase Auth on Android.
  static const _webClientId =
      '210511589455-90vu807op09vmokh1g9niflgid076dfd.apps.googleusercontent.com';

  GoogleSignIn get _googleSignIn => GoogleSignIn(
        scopes: const ['email', 'profile'],
        serverClientId: _webClientId,
      );

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  /// E-mail of an account whose login was lost (login page pre-fills it).
  /// Kept for backward compatibility with AuthScreen; prefer SessionStore.lostEmail.
  static String? recoveredEmail;

  static String? _afterUid;
  static DateTime _afterAt = DateTime(2000);

  /// Remember a real account so ensureSignedIn never creates a guest that
  /// would overwrite the saved Firebase session on disk.
  static void trackSession() {
    // idTokenChanges also fires when an anonymous guest is upgraded (linked).
    FirebaseAuth.instance.idTokenChanges().listen((u) async {
      try {
        if (u != null && !u.isAnonymous) {
          recoveredEmail = null;
          unawaited(SessionStore.save(u));
        }
      } catch (_) {}
    });
  }

  /// Wait until Firebase has restored the persisted user (or confirmed none).
  Future<User?> restoredUser() async {
    try {
      await SessionStore.ready.timeout(const Duration(seconds: 6));
    } catch (_) {}
    return _auth.currentUser;
  }

  /// Ensures an authenticated Firebase user so RTDB paths that require auth
  /// can be read. Prefer the existing real user; only create anonymous when
  /// there is truly no saved account.
  Future<User?> ensureSignedIn() async {
    try {
      final existing = await restoredUser();
      if (existing != null) return existing;

      // Never create a guest while a real login is expected: signing in
      // anonymously would overwrite the saved account on disk.
      if (SessionStore.snapshot != null || SessionStore.isLoggedIn) {
        return null;
      }
      // Also respect a previous real login flag that may still be migrating.
      try {
        final p = await SharedPreferences.getInstance();
        final old = p.getString('last_real_uid') ?? p.getString('session_v2');
        if (old != null && old.isNotEmpty) return null;
      } catch (_) {}

      final cred = await _auth.signInAnonymously();
      debugPrint('Signed in anonymously: ${cred.user?.uid}');
      return cred.user;
    } catch (e) {
      debugPrint('ensureSignedIn failed: $e');
      return null;
    }
  }

  /// Everything that follows a sign-in (push, device check, suspension).
  /// Runs in the background so the user lands on Home immediately.
  static void afterSignIn() {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.isAnonymous) return;
    final now = DateTime.now();
    if (_afterUid == u.uid && now.difference(_afterAt) < const Duration(seconds: 30)) {
      return;
    }
    _afterUid = u.uid;
    _afterAt = now;
    unawaited(SessionStore.save(u));
    unawaited(() async {
      // Profile row first (waits for the Supabase role claim, retries): without
      // it a new user's data never reaches the database.
      unawaited(UserService.instance.ensureRecord(u).catchError((Object e) {
        debugPrint('ensureRecord after sign-in failed: $e');
      }));
      await Future.wait<void>([
        PushService.onSignedIn().catchError((_) {}),
        DeviceGuardService.instance.register().then((res) {
          if (res['suspended'] == true) SuspensionGate.set(true);
        }).catchError((_) {}),
      ]);
      await SuspensionGate.check();
    }());
  }

  Future<UserCredential?> signInWithGoogle() async {
    // Clear any sticky Google session that failed previously.
    try {
      await _googleSignIn.signOut();
    } catch (_) {}

    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null; // cancelled

    final googleAuth = await googleUser.authentication;
    if (googleAuth.idToken == null) {
      throw FirebaseAuthException(
        code: 'missing-id-token',
        message:
            'Google did not return an ID token. Check Web client ID and SHA-1.',
      );
    }

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final current = _auth.currentUser;
    UserCredential result;

    if (current != null && current.isAnonymous) {
      try {
        result = await current.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'credential-already-in-use' ||
            e.code == 'email-already-in-use' ||
            e.code == 'provider-already-linked') {
          await _auth.signOut();
          result = await _auth.signInWithCredential(credential);
        } else {
          rethrow;
        }
      }
    } else {
      result = await _auth.signInWithCredential(credential);
    }

    afterSignIn();
    return result;
  }

  Future<UserCredential> signInWithEmail(String email, String password) async {
    final result =
        await _auth.signInWithEmailAndPassword(email: email, password: password);
    afterSignIn();
    return result;
  }

  Future<UserCredential> registerWithEmail(String email, String password,
      {String? name}) async {
    final result = await _auth.createUserWithEmailAndPassword(
        email: email, password: password);
    // Name first, so the profile row created by afterSignIn() already has it.
    if (name != null && name.trim().isNotEmpty) {
      try {
        await result.user?.updateDisplayName(name.trim());
      } catch (_) {}
    }
    afterSignIn();
    return result;
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    await SessionStore.clear();
    recoveredEmail = null;
    await _auth.signOut();
    // After explicit sign-out a guest is fine for public data.
    try {
      await _auth.signInAnonymously();
    } catch (_) {}
  }
}
