import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Small, fast, crash-safe cache for JSON answers (app list, banners, inbox ...).
///
///  * memory first (instant), then a file on disk (survives restarts)
///  * one file per key, written atomically (temp file + rename): a crash while
///    writing can never leave a half-written cache
///  * versioned folder: bump [_version] when a stored shape changes and every old
///    file is simply ignored and deleted
///  * NOT SharedPreferences: that is loaded completely into memory at start-up,
///    which makes every launch slower the more is cached in it
Object? _decodeJson(String s) => jsonDecode(s);

class CacheStore {
  CacheStore._();

  static const String _version = 'v2';
  static Directory? _dir;
  static final Map<String, Object?> _mem = {};
  static final Map<String, Future<void>> _writing = {};

  static Future<void> init() async {
    try {
      final base = await getApplicationSupportDirectory();
      _dir = Directory('${base.path}/cache_$_version');
      await _dir!.create(recursive: true);
      // remove the folders of older cache versions
      await for (final e in base.list()) {
        if (e is Directory &&
            e.path.contains('${Platform.pathSeparator}cache_') &&
            !e.path.endsWith('cache_$_version')) {
          unawaited(e.delete(recursive: true).catchError((_) => e));
        }
      }
    } catch (e) {
      debugPrint('CacheStore.init: $e'); // no disk cache, memory cache still works
      _dir = null;
    }
  }

  static String _name(String key) => key.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
  static File? _file(String key) => _dir == null ? null : File('${_dir!.path}/${_name(key)}.json');

  /// Already in memory? (no await, no disk) — null when not loaded yet.
  static Object? peek(String key) => _mem[key];

  static Future<Object?> read(String key) async {
    if (_mem.containsKey(key)) return _mem[key];
    final f = _file(key);
    if (f == null) return null;
    try {
      if (!await f.exists()) return null;
      final text = await f.readAsString();
      // a big list (all apps) must not be parsed on the UI isolate while the app is starting
      final v = text.length > 32 * 1024 ? await compute(_decodeJson, text) : jsonDecode(text);
      _mem[key] = v;
      return v;
    } catch (_) {
      // damaged file: forget it, the next network answer rewrites it
      unawaited(f.delete().catchError((_) => f));
      return null;
    }
  }

  /// Loads these keys into memory in parallel (call before the first frame).
  static Future<void> warm(List<String> keys) async {
    await Future.wait(keys.map((k) => read(k)));
  }

  static Future<void> write(String key, Object? json) {
    _mem[key] = json;
    final f = _file(key);
    if (f == null) return Future.value();
    // writes of the same key run one after another
    final prev = _writing[key] ?? Future.value();
    final next = prev.then((_) async {
      try {
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsString(jsonEncode(json), flush: true);
        await tmp.rename(f.path);
      } catch (e) {
        debugPrint('CacheStore.write($key): $e');
      }
    });
    _writing[key] = next;
    return next;
  }

  static Future<void> remove(String key) async {
    _mem.remove(key);
    final f = _file(key);
    try {
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Forget every key that starts with [prefix] (e.g. private data on sign-out).
  static Future<void> clearPrefix(String prefix) async {
    _mem.removeWhere((k, _) => k.startsWith(prefix));
    final d = _dir;
    if (d == null) return;
    try {
      final p = _name(prefix);
      await for (final e in d.list()) {
        final n = e.uri.pathSegments.last;
        if (e is File && n.startsWith(p)) await e.delete();
      }
    } catch (_) {}
  }
}
