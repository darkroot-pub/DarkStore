import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../data/datasources/supabase_extra_datasource.dart';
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
