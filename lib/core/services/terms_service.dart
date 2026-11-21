import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../data/datasources/supabase_extra_datasource.dart';
import '../../data/supabase/sb.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Terms & Community Agreement (`app_policy` in RTDB).
///
/// The user must accept again whenever the text (or its `version` field)
/// changes. People who accepted before this update are not asked again
/// until the text actually changes.
class TermsService {
  static const _kLegacy = 'terms_accepted';
  static const _kKey = 'terms_accepted_key';
  static const _kDate = 'terms_accepted_at';
  static const _kCache = 'terms_policy_cache';
  static const _kPending = 'terms_pending_acceptance';
  static const _kPendingEmail = 'terms_pending_email';
  static const _kPendingName = 'terms_pending_name';

  static const _fallback = {
    'title': 'DARK Store Terms',
    'content': 'Please use Dark Store responsibly.',
  };

  Future<Map<String, String>> fetchPolicy() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final m = await SupabaseExtraDatasource()
          .fetchAppPolicy()
          .timeout(const Duration(seconds: 4));
      if (m.isEmpty) {
        return {..._fallback, 'fallback': '1'};
      }
      String s(List<String> keys) {
        for (final k in keys) {
          final v = m[k]?.toString().trim() ?? '';
          if (v.isNotEmpty) return v;
        }
        return '';
      }

      final p = <String, String>{
        'title': s(['title']).isEmpty ? 'Terms' : s(['title']),
        'content': s(['content', 'body', 'text']),
        'version': s(['version']),
        'updatedAt': s(['updatedAt', 'updated', 'date']),
      };
      await prefs.setString(_kCache, jsonEncode(p));
      return p;
    } catch (e) {
      debugPrint('fetchPolicy: $e');
      final raw = prefs.getString(_kCache);
      if (raw != null) {
        try {
          return {
            ...Map<String, String>.from(jsonDecode(raw) as Map),
            'fallback': '1'
          };
        } catch (_) {}
      }
      return {..._fallback, 'fallback': '1'};
    }
  }

  /// The last policy text saved on this phone (no network), or null.
  Future<Map<String, String>?> cachedPolicy() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kCache);
    if (raw == null) return null;
    try {
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Version identifier of a policy (explicit `version` or a hash of the text).
  static String keyOf(Map<String, String> p) {
    final v = p['version'] ?? '';
    if (v.isNotEmpty) return 'v:$v';
    return 'h:${md5.convert(utf8.encode(p['content'] ?? '')).toString()}';
  }

  /// Legacy check (kept for the developer-terms gate in the submit screen).
  Future<bool> isAccepted() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kLegacy) ?? false;
  }

  /// True when the agreement page must be shown.
  Future<bool> needsAcceptance(Map<String, String> policy) async {
    final p = await SharedPreferences.getInstance();
    final stored = p.getString(_kKey);
    final legacy = p.getBool(_kLegacy) ?? false;
    final offline = policy['fallback'] == '1';
    if (offline) return stored == null && !legacy;
    final key = keyOf(policy);
    if (stored == null && legacy) {
      // Accepted before versioning existed: remember this text silently.
      await p.setString(_kKey, key);
      return false;
    }
    return stored != key;
  }

  // ---- per account (the agreement is shown after sign-in / sign-up) ----
  static String _uidKey(String uid) => 'terms_accepted_key_$uid';

  /// True when [uid] has not accepted this text yet (on this phone).
  Future<bool> needsAcceptanceFor(String uid, Map<String, String> policy) async {
    final stored = (await SharedPreferences.getInstance()).getString(_uidKey(uid));
    if (policy['fallback'] == '1') return stored == null; // offline: any earlier acceptance counts
    return stored != keyOf(policy);
  }

  /// Did this account already accept exactly this text (on another phone)?
  Future<bool> acceptedOnServer(String uid, Map<String, String> policy) async {
    if (policy['fallback'] == '1') return false;
    try {
      final row = await Sb.c
          .from('terms_agreements')
          .select('version')
          .eq('uid', uid)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));
      return row != null && row['version'] == keyOf(policy);
    } catch (_) {
      return false;
    }
  }

  Future<void> rememberFor(String uid, Map<String, String> policy) async {
    final p = await SharedPreferences.getInstance();
    if (policy['fallback'] != '1') await p.setString(_uidKey(uid), keyOf(policy));
    await p.setBool(_kLegacy, true);
  }

  /// Saves the acceptance on the phone and (best effort) in `terms_agreements`.
  Future<void> acceptFor(String uid, Map<String, String> policy,
      {String email = '', String name = ''}) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_uidKey(uid),
        policy['fallback'] == '1' ? 'offline' : keyOf(policy));
    await accept(policy);
    // Mark pending first: if the network write fails, the next launch retries
    // instead of trusting the local "already accepted" fast path forever.
    await p.setBool(_kPending, true);
    await p.setString(_kPendingEmail, email);
    await p.setString(_kPendingName, name);
    await retryPendingAcceptance();
  }

  /// Retries a server write that failed when the user first accepted. Safe to
  /// call at every startup; it is a no-op once the record exists locally.
  Future<void> retryPendingAcceptance() async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_kPending) != true) return;
    final uid = Sb.uid;
    if (uid.isEmpty) return;
    final policy = await cachedPolicy();
    if (policy == null) return;
    try {
      await SupabaseExtraDatasource().saveTermsAgreement(
        id: uid,
        email: p.getString(_kPendingEmail) ?? '',
        name: p.getString(_kPendingName) ?? '',
        version: keyOf(policy),
      );
      await p.setBool(_kPending, false);
    } catch (e) {
      debugPrint('saveTermsAgreement retry: $e');
    }
  }

  Future<void> accept([Map<String, String>? policy]) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kLegacy, true);
    await p.setInt(_kDate, DateTime.now().millisecondsSinceEpoch);
    if (policy != null && policy['fallback'] != '1') {
      await p.setString(_kKey, keyOf(policy));
    }
  }

  Future<DateTime?> acceptedOn() async {
    final p = await SharedPreferences.getInstance();
    final v = p.getInt(_kDate);
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }
}
