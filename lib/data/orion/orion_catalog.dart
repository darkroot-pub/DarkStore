import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'orion_logic.dart';
import 'orion_mirror.dart';
import 'orion_models.dart';

/// Everything one catalogue load produces.
class OrionCatalogData {
  final List<OrionApp> apps; // Android apps, releases attached
  final OrionConfig? config;
  final String source; // GitHub / JSDelivr / GitHack / Cache / Embedded
  final int at; // epoch ms
  const OrionCatalogData(this.apps, this.config, this.source, this.at);
}

/// Loads the Orion catalogue the way Orion's own client does:
///
///  config.json  ->  apps.json  +  mirror.json (releases)  +  stars.json
///
/// across three hosts (GitHub raw, jsDelivr, raw.githack) so a blocked host
/// costs one timeout, with the last good copy on disk and the bundled
/// `local_apps.json` as the final fallback.
class OrionCatalog {
  OrionCatalog._();

  static const _configUrls = [
    'https://raw.githubusercontent.com/RookieEnough/Orion-Data/main/config.json',
    'https://cdn.jsdelivr.net/gh/RookieEnough/Orion-Data@main/config.json',
    'https://raw.githack.com/RookieEnough/Orion-Data/main/config.json',
  ];
  static const _appsUrls = [
    'https://raw.githubusercontent.com/RookieEnough/Orion-Data/main/apps.json',
    'https://cdn.jsdelivr.net/gh/RookieEnough/Orion-Data@main/apps.json',
    'https://raw.githack.com/RookieEnough/Orion-Data/main/apps.json',
  ];
  static const _mirrorLabels = ['GitHub', 'JSDelivr', 'GitHack'];
  static const mirrorUrl =
      'https://raw.githubusercontent.com/RookieEnough/Orion-Data/data/mirror.json';
  static const starsUrl =
      'https://raw.githubusercontent.com/RookieEnough/Orion-Data/data/stars.json';

  static const _catalogFile = 'orion_catalog_v3.json';
  static const _mirrorFile = 'orion_mirror_v1.json';
  static const _fresh = Duration(hours: 6);

  static OrionCatalogData? _data;
  static OrionCatalogData? get data => _data;
  static Map<String, OrionApp> _byId = {};
  static Future<OrionCatalogData>? _inflight;

  /// Lookup by catalogue id (no prefix).
  static OrionApp? byId(String id) => _byId[id];

  /// Lookup by store id (`orion_<id>`).
  static OrionApp? byAppId(String appId) =>
      appId.startsWith('orion_') ? _byId[appId.substring(6)] : null;

  /// Drops the in-memory copy (used when the person switches the Orion catalogue off).
  static void clearMemory() {
    _data = null;
    _byId = {};
    _inflight = null;
  }

  static bool persistEnabled = true; // false while the source is off: a one-off lookup is not kept on disk

  static void _publish(OrionCatalogData d) {
    _data = d;
    _byId = {for (final a in d.apps) a.id: a};
  }

  static Future<File> _file(String n) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$n');
  }

  // ───────────────────────── public API ─────────────────────────

  /// Cached copy when fresh, otherwise the network, otherwise stale cache,
  /// otherwise the bundled catalogue. Concurrent callers share one load.
  static Future<OrionCatalogData> load({bool force = false}) {
    if (!force && _data != null && _isFresh(_data!)) {
      return Future.value(_data!);
    }
    return _inflight ??= _load(force).whenComplete(() => _inflight = null);
  }

  static bool _isFresh(OrionCatalogData d) =>
      DateTime.now().millisecondsSinceEpoch - d.at < _fresh.inMilliseconds;

  static Future<OrionCatalogData> _load(bool force) async {
    final cached = await _readCache();
    if (!force && cached != null && _isFresh(cached)) {
      _publish(cached);
      return cached;
    }
    // Old copy on disk: show it AT ONCE and refresh quietly a few seconds later
    // (the user never waits for the network when something is already there).
    if (!force && cached != null) {
      _publish(cached);
      _backgroundRefresh(cached);
      return cached;
    }
    try {
      final fresh = await _fetch(cached?.apps ?? const []);
      _publish(fresh);
      unawaited(_writeCache(fresh));
      return fresh;
    } catch (e) {
      debugPrint('Orion fetch failed: $e');
      if (cached != null) {
        final d = OrionCatalogData(cached.apps, cached.config, 'Cache', cached.at);
        _publish(d);
        return d;
      }
      final d = await _embedded();
      _publish(d);
      return d;
    }
  }

  /// Where the catalogue cache lives (read by the catalogue worker isolate).
  static Future<String> cachePath() async => (await _file(_catalogFile)).path;

  /// Makes sure a fresh catalogue is ON DISK without keeping it in the UI isolate
  /// (the catalogue worker reads the file itself). No-op while the file is fresh.
  /// Returns true only when the file on disk was actually replaced.
  static Future<bool> ensureCache() async {
    try {
      final f = await _file(_catalogFile);
      if (await f.exists()) {
        final age = DateTime.now().difference(await f.lastModified());
        if (age < _fresh) return false;
      }
    } catch (_) {}
    final cached = await _readCache();
    try {
      final fresh = await _fetch(cached?.apps ?? const <OrionApp>[]);
      await _writeCache(fresh);
      return true;
    } catch (e) {
      if (cached == null) rethrow; // an old copy on disk keeps working
      return false;
    }
  }

  /// Set by the provider: called when a quiet background refresh brought new data.
  static void Function()? onRefreshed;
  static bool _refreshing = false;

  static void _backgroundRefresh(OrionCatalogData cached) {
    if (_refreshing) return;
    _refreshing = true;
    unawaited(Future<void>.delayed(const Duration(seconds: 6), () async {
      try {
        final fresh = await _fetch(cached.apps);
        _publish(fresh);
        unawaited(_writeCache(fresh));
        onRefreshed?.call();
      } catch (e) {
        debugPrint('Orion background refresh failed: $e'); // keep the old copy
      } finally {
        _refreshing = false;
      }
    }));
  }

  // ───────────────────────── network ─────────────────────────

  static String _bust(String url, String ts) =>
      '$url${url.contains('?') ? '&' : '?'}t=$ts';
  static String _host(String u) => Uri.tryParse(u)?.host ?? '';

  static Future<String> _text(String url, Duration timeout) async {
    final r = await http
        .get(Uri.parse(url), headers: const {
          'Cache-Control': 'no-cache',
          'User-Agent': 'DarkStore',
        })
        .timeout(timeout);
    if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}', uri: Uri.parse(url));
    return utf8.decode(r.bodyBytes);
  }

  /// First host that answers; hosts that cannot be reached at all are
  /// skipped for the rest of this load (a blocked host costs one timeout).
  static Future<String> _first(
      List<String> urls, Set<String> dead, Duration timeout) async {
    Object last = const SocketException('No reachable host');
    for (final u in urls.toSet()) {
      final h = _host(u);
      if (dead.contains(h)) continue;
      try {
        return await _text(u, timeout);
      } on HttpException catch (e) {
        last = e;
      } catch (e) {
        last = e;
        dead.add(h);
      }
    }
    throw last;
  }

  static Future<OrionCatalogData> _fetch(List<OrionApp> old) async {
    final ts = DateTime.now().millisecondsSinceEpoch.toString();
    final dead = <String>{};
    Object? lastError;

    for (var i = 0; i < _configUrls.length; i++) {
      if (dead.contains(_host(_configUrls[i]))) continue;
      try {
        String cfgText;
        try {
          cfgText = await _text(
              _bust(_configUrls[i], ts), const Duration(seconds: 12));
        } on HttpException {
          rethrow;
        } catch (_) {
          dead.add(_host(_configUrls[i])); // unreachable host: skip it from now on
          rethrow;
        }
        final cfg = OrionConfig.fromJson(jsonDecode(cfgText) as Map);
        final appsUrl = cfg.appsJsonUrl.isEmpty ? _appsUrls[i] : cfg.appsJsonUrl;
        final mUrl = (cfg.mirrorJsonUrl?.isNotEmpty ?? false) ? cfg.mirrorJsonUrl! : mirrorUrl;

        // apps.json first (needed to know which mirror repos to keep)
        final appsFuture = _first(
            [...rawMirrors(appsUrl).map((u) => _bust(u, ts)), _appsUrls[i]],
            dead,
            const Duration(seconds: 40));
        final starsFuture = _stars(dead);
        final text = await appsFuture;
        // parse + sanitise every app OFF the UI thread
        var apps = await compute(_parseAppsText, text);
        final mirrorRaw = await _mirror(rawMirrors(mUrl), wantedMirrorKeys(apps));
        final stars = await starsFuture;
        // attach releases + stars OFF the UI thread as well
        apps = await compute(_finishApps, _FinishArgs(apps, mirrorRaw, stars, old));
        return OrionCatalogData(
            apps, cfg, _mirrorLabels[i], DateTime.now().millisecondsSinceEpoch);
      } catch (e) {
        lastError = e;
      }
    }
    throw lastError ?? const SocketException('Orion catalogue unreachable');
  }

  static dynamic _decodeJson(String s) => jsonDecode(s);

  static List<OrionApp> _parseApps(List raw) {
    final out = <OrionApp>[];
    for (final r in raw) {
      final a = sanitizeApp(r);
      if (a != null && a.platform == 'Android') out.add(a);
    }
    return out;
  }

  static Future<Map<String, int>?> _stars(Set<String> dead) async {
    try {
      final t = await _first(rawMirrors(starsUrl), dead, const Duration(seconds: 15));
      final m = jsonDecode(t) as Map;
      return {for (final e in m.entries) '${e.key}'.toLowerCase(): (e.value as num).toInt()};
    } catch (_) {
      return null;
    }
  }

  /// Mirror: revalidated by ETag (a 304 reuses the slim copy on disk), fetched
  /// and parsed in an isolate, falling back to the last good copy when no host
  /// answers. Returns the RAW maps; turning them into releases happens in an
  /// isolate too (see [_finishApps]).
  static Future<Map?> _mirror(List<String> urls, Set<String> wanted) async {
    String etag = '';
    Map? saved;
    try {
      final f = await _file(_mirrorFile);
      if (await f.exists()) {
        final j = await compute(_readJsonMap, f.path);
        if (j != null) {
          saved = j['data'] as Map?;
          etag = '${j['etag'] ?? ''}';
          // a 304 is only valid while we still ask for the same repos
          final had = ((j['wanted'] as List?) ?? const []).map((e) => '$e').toSet();
          if (had.length != wanted.length || !wanted.every(had.contains)) etag = '';
        }
      }
    } catch (_) {}

    OrionMirrorOut out;
    try {
      out = await fetchMirror(urls, etag, wanted);
    } catch (e) {
      debugPrint('Orion mirror isolate: $e');
      out = const OrionMirrorOut('error', '', null);
    }
    if (out.status == 'ok' && out.data != null) {
      unawaited(() async {
        try {
          final path = (await _file(_mirrorFile)).path;
          await compute(_writeJson, (
            path,
            <String, Object?>{
              'etag': out.etag,
              'at': DateTime.now().millisecondsSinceEpoch,
              'wanted': wanted.toList(),
              'data': out.data,
            }
          ));
        } catch (_) {}
      }());
      return out.data!;
    }
    return saved; // 304 or offline
  }

  // ───────────────────────── disk + embedded ─────────────────────────

  static Future<OrionCatalogData?> _readCache() async {
    try {
      final f = await _file(_catalogFile);
      if (!await f.exists()) return null;
      // several MB of JSON + ~1,200 apps: decoded and built off the UI thread
      return await compute(_readCacheIsolate, f.path);
    } catch (e) {
      debugPrint('Orion cache read: $e');
      return null;
    }
  }

  static Future<void> _writeCache(OrionCatalogData d) async {
    if (!persistEnabled) return;
    try {
      final path = (await _file(_catalogFile)).path;
      await compute(_writeCacheIsolate, (path, d)); // encode + write off the UI thread
    } catch (e) {
      debugPrint('Orion cache write: $e');
    }
  }

  /// Bundled `local_apps.json`: the 18 core apps, no releases attached.
  static Future<OrionCatalogData> _embedded() async {
    final raw = jsonDecode(await rootBundle.loadString('assets/orion/local_apps.json'));
    final apps = _parseApps(raw as List);
    return OrionCatalogData(apps, null, 'Embedded', 0);
  }
}


// ───────────────────────── isolate entry points ─────────────────────────
// Everything below runs in a background isolate: none of it may touch the UI.

List<OrionApp> _parseAppsText(String text) {
  final raw = jsonDecode(text);
  if (raw is! List) throw const FormatException('apps.json is not a list');
  return OrionCatalog._parseApps(raw);
}

class _FinishArgs {
  final List<OrionApp> apps;
  final Map? mirrorRaw;
  final Map<String, int>? stars;
  final List<OrionApp> old;
  const _FinishArgs(this.apps, this.mirrorRaw, this.stars, this.old);
}

List<OrionApp> _finishApps(_FinishArgs a) {
  var apps = a.apps;
  final mirror = a.mirrorRaw == null ? null : mirrorFromMaps(a.mirrorRaw!);
  if (mirror != null) {
    apps = [for (final x in apps) processItem(x, mirror)];
  } else {
    apps = carryVersions(apps, a.old); // keep last known releases
  }
  return withStars(apps, a.stars, a.old);
}

Map? _readJsonMap(String path) {
  try {
    final j = jsonDecode(File(path).readAsStringSync());
    return j is Map ? j : null;
  } catch (_) {
    return null;
  }
}

void _writeJson((String, Object?) a) {
  File(a.$1).writeAsStringSync(jsonEncode(a.$2));
}

OrionCatalogData? _readCacheIsolate(String path) {
  try {
    final j = jsonDecode(File(path).readAsStringSync()) as Map;
    final apps = [
      for (final e in (j['apps'] as List? ?? const []))
        if (e is Map) OrionApp.fromMap(e)
    ];
    if (apps.isEmpty) return null;
    return OrionCatalogData(
      apps,
      j['config'] is Map ? OrionConfig.fromJson(j['config'] as Map) : null,
      '${j['source'] ?? 'Cache'}',
      (j['at'] as num?)?.toInt() ?? 0,
    );
  } catch (_) {
    return null;
  }
}

void _writeCacheIsolate((String, OrionCatalogData) a) {
  final d = a.$2;
  File(a.$1).writeAsStringSync(jsonEncode({
    'at': d.at,
    'source': d.source,
    'config': d.config?.toJson(),
    'apps': d.apps.map((x) => x.toMap()).toList(),
  }));
}


/// Catalogue from a cache file; used by the catalogue worker isolate.
OrionCatalogData? readOrionCacheFile(String path) => _readCacheIsolate(path);
