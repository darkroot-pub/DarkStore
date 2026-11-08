import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../data/datasources/supabase_extra_datasource.dart';
import '../../data/supabase/sb.dart';

/// Keeps the user's profile row (`public.users` in Supabase) in step with
/// Firebase Auth. Edits are partial updates, so `isPremiumMember`,
/// `isSuspended` ... are never wiped by a profile edit (and the database does
/// not let the app change them at all).
class UserService {
  UserService._();
  static final instance = UserService._();

  Future<void>? _ensuring;
  String _ensuringUid = '';

  /// Creates the profile row when missing. Safe to call on every sign-in; calls
  /// for the same user that overlap share one run. Throws when it could not be
  /// done (callers decide whether to retry).
  Future<void> ensureRecord(User user) {
    if (user.isAnonymous) return Future.value();
    if (_ensuring != null && _ensuringUid == user.uid) return _ensuring!;
    _ensuringUid = user.uid;
    final run = _ensureWithRetry(user).whenComplete(() {
      _ensuring = null;
    });
    _ensuring = run;
    return run;
  }

  Future<void> _ensureWithRetry(User user) async {
    Object? last;
    for (var i = 0; i < 4; i++) {
      try {
        // Requests only run as this user once the token carries the claim.
        if (!await Sb.waitForAuth()) {
          throw StateError('Supabase login not ready (token has no role claim)');
        }
        await _ensureOnce(user);
        return;
      } catch (e) {
        last = e;
        debugPrint('ensureRecord try ${i + 1} failed: $e');
        await Future<void>.delayed(Duration(seconds: 2 * (i + 1)));
      }
    }
    throw last ?? StateError('ensureRecord failed');
  }

  Future<void> _ensureOnce(User user) async {
    final rows = Sb.rows(
        await Sb.c.from('users').select().eq('uid', user.uid).limit(1));
    if (rows.isNotEmpty) {
      final r = rows.first;
      final fix = <String, Object?>{};
      final verified = user.emailVerified || _isGoogle(user);
      if (r['is_email_verified'] != verified) fix['is_email_verified'] = verified;
      // `dev_name` is the one name shown everywhere: never leave it empty.
      if (Sb.s(r['dev_name']).trim().isEmpty) {
        var dev = '';
        for (final k in ['display_name', 'user_name']) {
          if (Sb.s(r[k]).trim().isNotEmpty) {
            dev = Sb.s(r[k]).trim();
            break;
          }
        }
        if (dev.isEmpty) dev = (user.email ?? 'User').split('@').first;
        fix['dev_name'] = dev;
      }
      if (fix.isNotEmpty) {
        await Sb.c.from('users').update(fix).eq('uid', user.uid);
        Sb.notify('users');
      }
      return;
    }
    final name = (user.displayName ?? '').trim().isNotEmpty
        ? user.displayName!.trim()
        : (user.email ?? 'User').split('@').first;
    try {
      await Sb.c.from('users').insert({
        'uid': user.uid,
        'email': user.email ?? '',
        'user_name': name,
        'display_name': name,
        'dev_name': name,
        'profile_photo_url': user.photoURL ?? '',
        'role': 'user',
        'is_developer': false,
        'is_premium_member': false,
        'is_suspended': false,
        'is_email_verified': user.emailVerified || _isGoogle(user),
      });
      Sb.notify('users');
    } on PostgrestException catch (e) {
      // 23505 = the row appeared meanwhile (another call / the sign-up trigger): fine.
      if (e.code != '23505') rethrow;
    }
  }

  bool _isGoogle(User user) =>
      user.providerData.any((p) => p.providerId == 'google.com');

  /// Partial update — only the given fields are written.
  Future<void> patch(String uid, Map<String, Object?> fields) async {
    if (uid.isEmpty || fields.isEmpty) return;
    if (!await Sb.waitForAuth()) {
      throw StateError(
          'Your account is still being set up. Please wait a moment and try again.');
    }
    final ds = SupabaseExtraDatasource();
    final data = Map<String, dynamic>.from(fields);
    if (await ds.updateUserProfile(uid, data)) return;
    // No profile row yet (new account): create it, then save the edit.
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.uid != uid) {
      throw StateError('Profile not found. Please sign in again.');
    }
    await ensureRecord(u);
    if (!await ds.updateUserProfile(uid, data)) {
      throw StateError('Could not save your profile. Please try again.');
    }
  }

  /// Returns true when the signed-in account is flagged as suspended.
  Future<bool> isSuspended(String uid) async {
    try {
      final r = Sb.rows(await Sb.c
          .from('users')
          .select('is_suspended')
          .eq('uid', uid)
          .limit(1));
      return r.isNotEmpty && r.first['is_suspended'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<String> suspensionReason(String uid) async {
    try {
      final r = Sb.rows(await Sb.c
          .from('users')
          .select('suspension_reason')
          .eq('uid', uid)
          .limit(1));
      return r.isEmpty ? '' : Sb.s(r.first['suspension_reason']);
    } catch (_) {
      return '';
    }
  }
}
