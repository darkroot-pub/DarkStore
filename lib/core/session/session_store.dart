import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cache/cache_store.dart';

/// Lightweight snapshot of the last real (non-guest) account.
/// Used only for optimistic UI and to pre-fill the login email when a session
/// is genuinely lost. Firebase Auth is always the source of truth.
class SessionSnapshot {
  final String uid, email, name, photo;
  final int savedAt;
  const SessionSnapshot(this.uid, this.email, this.name, this.photo, this.savedAt);

  Map<String, dynamic> toJson() =>
      {'uid': uid, 'email': email, 'name': name, 'photo': photo, 'at': savedAt};

  static SessionSnapshot? fromJson(Object? v) {
    if (v is! Map) return null;
    final uid = '${v['uid'] ?? ''}';
    if (uid.isEmpty) return null;
    return SessionSnapshot(
      uid,
      '${v['email'] ?? ''}',
      '${v['name'] ?? ''}',
      '${v['photo'] ?? ''}',
      int.tryParse('${v['at'] ?? 0}') ?? 0,
    );
  }
}

/// Clean session layer for both new installs and users who upgraded from the
/// old Kotlin / previous Flutter builds.
///
/// Rules:
///  1. Firebase Auth is the only source of truth for "who is signed in".
///  2. A local snapshot is kept so the app can open Home instantly and so the
///     login screen can pre-fill the e-mail if the session is really gone.
///  3. We never create an anonymous guest while a real account is expected.
///  4. Explicit sign-out is the only path that fully forgets the user.
///  5. Old preference keys from previous session systems are wiped once.
class SessionStore {
  SessionStore._();

  static const _kSnap = 'session_v3';
  static const _kLastEmail = 'session_v3_last_email';
  static const _kMigrated = 'session_v3_migrated';

  /// Snapshot of the last real account (null after explicit sign-out or when
  /// Firebase confirms nobody is signed in).
  static SessionSnapshot? snapshot;

  /// E-mail to pre-fill on the login page when a previously saved session is gone.
  static String? lostEmail;

  /// True after Firebase has emitted at least one auth state in this process.
  static bool confirmed = false;

  /// Shown once on the login page after an unexpected session loss.
  static bool lostNoticePending = false;

  static final ValueNotifier<int> changed = ValueNotifier<int>(0);
  static final Completer<void> _ready = Completer<void>();
  static Future<void> get ready => _ready.future;

  static Timer? _graceTimer;
  static StreamSubscription<User?>? _sub;

  /// Real (non-guest) account present?
  /// Before Firebase answers we trust the local snapshot (optimistic open).
  static bool get isLoggedIn {
    final u = FirebaseAuth.instance.currentUser;
    if (u != null && !u.isAnonymous) return true;
    if (confirmed) return false;
    return snapshot != null;
  }

  /// One-time cleanup of every previous session key so old / broken state
  /// cannot fight the new architecture.
  static Future<void> _migrateOnce(SharedPreferences p) async {
    if (p.getBool(_kMigrated) == true) return;
    const oldKeys = [
      'session_v2',
      'session_v2_last_email',
      'last_real_uid',
      'last_real_email',
      'last_real_provider',
      'unexpected_signout_at',
      // legacy Kotlin / early Flutter leftovers
      'is_logged_in',
      'user_uid',
      'user_email',
      'user_name',
      'auth_refresh_token',
    ];
    for (final k in oldKeys) {
      await p.remove(k);
    }
    await p.setBool(_kMigrated, true);
  }

  static Future<void> init() async {
    try {
      final p = await SharedPreferences.getInstance();
      await _migrateOnce(p);
      final raw = p.getString(_kSnap);
      if (raw != null) {
        snapshot = SessionSnapshot.fromJson(jsonDecode(raw));
      }
      // Prefer the dedicated last-email key if the snapshot has none.
      if ((snapshot?.email ?? '').isEmpty) {
        final e = p.getString(_kLastEmail);
        if (e != null && e.isNotEmpty && snapshot != null) {
          snapshot = SessionSnapshot(
            snapshot!.uid,
            e,
            snapshot!.name,
            snapshot!.photo,
            snapshot!.savedAt,
          );
        }
      }
    } catch (_) {
      snapshot = null;
    }
  }

  /// Start listening to Firebase. Call once after Firebase.initializeApp.
  static void startConfirming() {
    _sub?.cancel();
    _sub = FirebaseAuth.instance.authStateChanges().listen(_onAuth);
  }

  static void _finish() {
    confirmed = true;
    changed.value++;
    if (!_ready.isCompleted) _ready.complete();
  }

  static Future<void> _onAuth(User? u) async {
    try {
      if (u != null && !u.isAnonymous) {
        // Real account present — keep snapshot in sync and clear any "lost" state.
        _graceTimer?.cancel();
        _graceTimer = null;
        if (snapshot?.uid != u.uid) {
          await save(u);
        }
        lostEmail = null;
        lostNoticePending = false;
        _finish();
        return;
      }

      // null or anonymous
      if (!confirmed && snapshot != null) {
        // Optimistic: Firebase may still be restoring the saved login on a
        // slow device. Give it a short grace period before declaring loss.
        _graceTimer ??= Timer(const Duration(seconds: 5), () async {
          final cur = FirebaseAuth.instance.currentUser;
          if (cur != null && !cur.isAnonymous) {
            await save(cur);
            lostEmail = null;
            lostNoticePending = false;
            _finish();
          } else {
            await _declareLost();
          }
        });
        return;
      }

      if (confirmed && snapshot != null) {
        // Session disappeared while the app was running and we did not sign out.
        await _declareLost();
        return;
      }

      // Fresh install / already signed out — nothing to do.
      _finish();
    } catch (e) {
      debugPrint('SessionStore._onAuth: $e');
      _finish();
    }
  }

  static Future<void> _declareLost() async {
    lostEmail = snapshot?.email;
    if ((lostEmail ?? '').isEmpty) {
      try {
        final p = await SharedPreferences.getInstance();
        lostEmail = p.getString(_kLastEmail);
      } catch (_) {}
    }
    lostNoticePending = lostEmail != null && lostEmail!.isNotEmpty;
    await _forget(keepEmail: true);
    _finish();
  }

  /// Persist a real user. Safe to call after every successful sign-in.
  static Future<void> save(User u) async {
    if (u.isAnonymous) return;
    final s = SessionSnapshot(
      u.uid,
      u.email ?? '',
      u.displayName ?? '',
      u.photoURL ?? '',
      DateTime.now().millisecondsSinceEpoch,
    );
    snapshot = s;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kSnap, jsonEncode(s.toJson()));
      if (s.email.isNotEmpty) await p.setString(_kLastEmail, s.email);
    } catch (_) {}
    changed.value++;
  }

  /// Explicit sign-out: forget the user and private caches.
  static Future<void> clear() async {
    _graceTimer?.cancel();
    _graceTimer = null;
    lostEmail = null;
    lostNoticePending = false;
    await _forget(keepEmail: false);
    changed.value++;
  }

  static Future<void> _forget({required bool keepEmail}) async {
    snapshot = null;
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_kSnap);
      if (!keepEmail) await p.remove(_kLastEmail);
    } catch (_) {}
    // Private data of the previous user must never appear for the next one.
    await CacheStore.clearPrefix('live_inbox_');
    await CacheStore.clearPrefix('live_me_');
  }
}
