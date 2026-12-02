import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apps from the OTHER sources (Orion, F-Droid) that the admin hid from the store.
///
/// The admin app keeps a list in `app_config.sourceBlocklist` = `{items: [{pkg, name, source}]}`:
///  * `pkg`    package name (`org.example.app`), or a store id (`fdroid_org.example.app`, `orion_<id>`)
///  * `source` `all` (default), `orion` or `fdroid`
/// The list is boiled down to a set of short [tokens] so the catalogue worker (a separate isolate) can test
/// every app with one set lookup. DarkStore's own apps are never affected.
class SourceBlocklist {
  SourceBlocklist._();

  /// The tokens in force right now (read from the saved copy at start-up, kept current by the live list).
  static Set<String> current = const {};

  static const _prefKey = 'src_blocklist_v1';

  /// `orion:com.x`, `fdroid:org.y` (by package) or `id:fdroid_org.y` (by store id).
  static Set<String> tokens(Iterable<Object?> items) {
    final out = <String>{};
    for (final raw in items) {
      if (raw is! Map) continue;
      final pkg = '${raw['pkg'] ?? ''}'.trim().toLowerCase();
      if (pkg.isEmpty) continue;
      if (pkg.startsWith('orion_') || pkg.startsWith('fdroid_')) {
        out.add('id:$pkg');
        continue;
      }
      final src = '${raw['source'] ?? 'all'}'.trim().toLowerCase();
      if (src == 'orion' || src == 'all' || src.isEmpty) out.add('orion:$pkg');
      if (src == 'fdroid' || src == 'all' || src.isEmpty) out.add('fdroid:$pkg');
    }
    return out;
  }

  /// Is this catalogue app hidden? [source] is `orion` or `fdroid`; [id] is the store id with its prefix.
  static bool isBlocked(Set<String> tokens, {required String source, required String pkg, required String id}) {
    if (tokens.isEmpty) return false;
    if (id.isNotEmpty && tokens.contains('id:${id.toLowerCase()}')) return true;
    return pkg.isNotEmpty && tokens.contains('$source:${pkg.toLowerCase()}');
  }

  /// Reads the saved copy (the last list the phone saw), so a hidden app stays hidden when offline.
  static Future<String> loadCached() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_prefKey);
      if (s != null && s.isNotEmpty) {
        final v = jsonDecode(s);
        if (v is List) current = tokens(v);
      }
    } catch (_) {}
    return '';
  }

  static Future<void> saveCached(List<Map<String, dynamic>> items) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_prefKey, jsonEncode(items));
    } catch (_) {}
  }

  /// True when the two token sets differ (a reload of the catalogue is needed).
  static bool changed(Set<String> a, Set<String> b) => !setEquals(a, b);
}
