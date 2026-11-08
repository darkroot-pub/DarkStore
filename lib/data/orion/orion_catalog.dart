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
        final rawApps = await compute(_decodeJson, await appsFuture);
        if (rawApps is! List) throw const FormatException('apps.json is not a list');

        var apps = _parseApps(rawApps);

        final mirror = await _mirror(rawMirrors(mUrl), wantedMirrorKeys(apps));
        if (mirror != null) {
          apps = [for (final a in apps) processItem(a, mirror)];
        } else {
          apps = carryVersions(apps, old); // keep last known releases
        }
        apps = withStars(apps, await starsFuture, old);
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

  /// Mirror: revalidated by ETag (a 304 reuses the slim copy on disk), parsed
  /// in an isolate, and falling back to the last good copy when no host answers.
  static Future<Map<String, List<OrionMirrorRelease>>?> _mirror(
      List<String> urls, Set<String> wanted) async {
    String etag = '';
    Map? saved;
    try {
      final f = await _file(_mirrorFile);
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map;
        saved = j['data'] as Map?;
        etag = '${j['etag'] ?? ''}';
        // a 304 is only valid while we still ask for the same repos
        final had = ((j['wanted'] as List?) ?? const []).map((e) => '$e').toSet();
        if (had.length != wanted.length || !wanted.every(had.contains)) etag = '';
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
          await (await _file(_mirrorFile)).writeAsString(jsonEncode({
            'etag': out.etag,
            'at': DateTime.now().millisecondsSinceEpoch,
            'wanted': wanted.toList(),
            'data': out.data,
          }));
        } catch (_) {}
      }());
      return mirrorFromMaps(out.data!);
    }
    if (saved != null) return mirrorFromMaps(saved); // 304 or offline
    return null;
  }

  // ───────────────────────── disk + embedded ─────────────────────────

  static Future<OrionCatalogData?> _readCache() async {
    try {
      final f = await _file(_catalogFile);
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map;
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
    } catch (e) {
      debugPrint('Orion cache read: $e');
      return null;
    }
  }

  static Future<void> _writeCache(OrionCatalogData d) async {
    try {
      await (await _file(_catalogFile)).writeAsString(jsonEncode({
        'at': d.at,
        'source': d.source,
        'config': d.config?.toJson(),
        'apps': d.apps.map((a) => a.toMap()).toList(),
      }));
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
