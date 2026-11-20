import 'dart:async';
import 'dart:convert';
import '../../core/utils/game_categories.dart';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../core/errors/app_exception.dart';
import '../../core/services/app_prefs.dart';
import '../../core/catalog/ingest_pacer.dart';
import '../models/app_model.dart';
import 'fdroid_stream.dart';

/// One F-Droid style repository we read apps from.
class FdroidRepo {
  final String id;
  final String name;
  final String url;
  const FdroidRepo(this.id, this.name, this.url);
}

/// Small record of the last successful catalogue refresh.
class FdroidMeta {
  final DateTime updated;
  final int count;
  const FdroidMeta(this.updated, this.count);
}

enum FdroidPhase { idle, downloading, processing, ready, error }

/// Where the catalogue load currently is (for progress UI).
class FdroidProgress {
  final FdroidPhase phase;

  /// Megabytes received so far while [phase] is downloading.
  final double megabytes;
  const FdroidProgress(this.phase, [this.megabytes = 0]);
}

/// Reads the public F-Droid catalogue (https://f-droid.org) and turns it into
/// [AppModel]s so they can be browsed and installed like any DarkStore app.
///
/// The full index (`index-v2.json`) is big (tens of MB), so it is downloaded
/// once and split in an isolate into
///  * a small list cache (name, icon, category, version …) used by the feeds, and
///  * a details file (one JSON line per app) that is read only when an app's
///    page is opened.
/// Both are refreshed at most once a day (or on demand).
class FdroidDatasource {
  static const String repoUrl = 'https://f-droid.org/repo';
  static const String indexUrl = '$repoUrl/index-v2.json';

  /// Sources, in priority order: when the same package is in both, the first
  /// one wins. Both publish the same `index-v2.json` format.
  static const List<FdroidRepo> repos = [
    FdroidRepo('fdroid', 'F-Droid', repoUrl),
    FdroidRepo('izzy', 'IzzyOnDroid', 'https://apt.izzysoft.de/fdroid/repo'),
  ];
  static const Duration cacheMaxAge = Duration(hours: 24);

  /// Bump when the cached row format changes so old caches are ignored.
  static const int cacheVersion = 6;

  /// Prefix of every F-Droid app id inside DarkStore. Contains no '.', so it
  /// is a valid Firebase key (reviews, chat links and so on keep working).
  static const String idPrefix = 'fdroid_';

  /// F-Droid category shown in the Games tab instead of the Home feed.
  static const String gamesCategory = 'Games';

  static String idForPackage(String pkg) =>
      '$idPrefix${pkg.replaceAll('.', '_')}';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(minutes: 10),
    followRedirects: true,
    headers: {'User-Agent': 'DarkStore'},
  ));

  Future<String> _dir() async =>
      (await getApplicationSupportDirectory()).path;

  /// When the catalogue was last refreshed from the network (null if never).
  static Future<FdroidMeta?> readMeta() async {
    try {
      final dir = (await getApplicationSupportDirectory()).path;
      final f = File('$dir/fdroid_meta.json');
      if (!await f.exists()) return null;
      final m = jsonDecode(await f.readAsString());
      if (m is! Map) return null;
      return FdroidMeta(
        DateTime.fromMillisecondsSinceEpoch((m['ts'] as num?)?.toInt() ?? 0),
        (m['count'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Where the list cache lives (read by the catalogue worker isolate).
  static Future<String> listCachePath() async =>
      '${(await getApplicationSupportDirectory()).path}/fdroid_list.json';

  /// Makes sure a fresh catalogue is ON DISK (downloads + parses in isolates when it
  /// is missing or older than [cacheMaxAge]) WITHOUT handing the apps to the UI
  /// thread. The catalogue worker reads the file itself.
  /// Returns true only when the files on disk were actually replaced.
  Future<bool> ensureCache({
    bool force = false,
    void Function(FdroidProgress)? onProgress,
  }) async {
    final dir = await _dir();
    final listFile = File('$dir/fdroid_list.json');
    final detailsFile = File('$dir/fdroid_details.ndjson');
    if (!force && await listFile.exists()) {
      final meta = await readMeta();
      if (meta != null &&
          DateTime.now().difference(meta.updated) < cacheMaxAge) {
        return false;
      }
    }
    await _downloadAndParse(listFile, detailsFile, onProgress, wantModels: false);
    return true;
  }

  /// Returns every F-Droid app (light version, no long texts). Uses the
  /// on-disk cache while it is fresh.
  static bool _refreshing = false;

  Future<List<AppModel>> load({
    bool force = false,
    void Function(FdroidProgress)? onProgress,
    void Function()? onRefreshed,

    /// First run only (nothing on disk): awaited before the big download starts,
    /// so the app can finish its other loading first (see fdroidGateProvider).
    Future<void> Function()? beforeFirstDownload,
  }) async {
    final dir = await _dir();
    final listFile = File('$dir/fdroid_list.json');
    final detailsFile = File('$dir/fdroid_details.ndjson');
    final cached = await _readCacheModels(listFile);

    final fresh = cached != null &&
        DateTime.now().millisecondsSinceEpoch - cached.timestamp <
            cacheMaxAge.inMilliseconds;
    if (cached != null && fresh && !force) return cached.apps;

    // Old cache: show it AT ONCE and refresh quietly in the background a few
    // seconds later (the user never waits for a tens-of-MB download again).
    if (cached != null && !force) {
      if (!_refreshing) {
        _refreshing = true;
        unawaited(Future<void>.delayed(const Duration(seconds: 8), () async {
          try {
            await _downloadAndParse(listFile, detailsFile, null);
            onRefreshed?.call();
          } catch (_) {
            // offline / Wi-Fi only: keep showing the old catalogue
          } finally {
            _refreshing = false;
          }
        }));
      }
      return cached.apps;
    }

    // Very first run (no cache): let Home show the DarkStore apps and settle
    // before the big download starts, so the two never fight for the CPU.
    if (cached == null && !force) {
      if (beforeFirstDownload != null) {
        await beforeFirstDownload();
      } else {
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    }

    try {
      return await _downloadAndParse(listFile, detailsFile, onProgress);
    } catch (e) {
      // Offline or F-Droid is down: stale data is better than nothing.
      // A forced (manual) refresh reports the failure instead of hiding it.
      if (cached != null && !force) return cached.apps;
      if (e is DataException) rethrow;
      throw DataException('Could not load the F-Droid catalogue', e);
    }
  }

  /// Fills in everything F-Droid knows about [slim] (full description,
  /// screenshots, permissions, links, version history …).
  Future<AppModel> withDetails(AppModel slim) async {
    try {
      final dir = await _dir();
      final row = await compute(findFdroidDetails,
          <String, String>{'path': '$dir/fdroid_details.ndjson', 'pkg': slim.packageName});
      if (row == null) return slim;
      return _fullModel(row) ?? slim;
    } catch (_) {
      return slim;
    }
  }

  /// Reads the list cache AND builds the app models in a background isolate:
  /// ~5,800 apps are never decoded or constructed on the UI thread.
  Future<_CacheModels?> _readCacheModels(File f) async {
    try {
      if (!await f.exists()) return null;
      return await compute(_decodeCacheModels, f.path);
    } catch (_) {
      return null;
    }
  }

  Future<List<AppModel>> _downloadAndParse(
    File listFile,
    File detailsFile,
    void Function(FdroidProgress)? onProgress, {
    // false: only refresh the files on disk, nothing is handed back to the UI thread
    bool wantModels = true,
  }) async {
    if (await AppPrefs.instance.wifiOnly()) {
      final nets = await Connectivity().checkConnectivity();
      final onWifi = nets.contains(ConnectivityResult.wifi) ||
          nets.contains(ConnectivityResult.ethernet);
      if (!onWifi) {
        throw const DataException(
            'Wi‑Fi only downloads is on. Connect to Wi‑Fi (the F-Droid catalogue is large) or turn it off in Settings.');
      }
    }

    final tmpDir = await getTemporaryDirectory();
    final newDetails = File('${detailsFile.path}.tmp');
    final tmps = <File>[
      for (final r in repos) File('${tmpDir.path}/index_v2_${r.id}.json'),
    ];
    try {
      onProgress?.call(const FdroidProgress(FdroidPhase.downloading));
      // Download every source in parallel; one failing source is not fatal.
      Object? firstError;
      final ok = <int>[];
      await Future.wait([
        for (var i = 0; i < repos.length; i++)
          _dio.download('${repos[i].url}/index-v2.json', tmps[i].path).then((_) {
            ok.add(i);
          }).catchError((Object e) {
            firstError ??= e;
          }),
      ]);
      if (ok.isEmpty) {
        throw DataException('Could not download the app catalogue', firstError);
      }
      ok.sort(); // keep priority order

      onProgress?.call(const FdroidProgress(FdroidPhase.processing));
      final args = <String, String>{
        'details': newDetails.path,
        'list': listFile.path,
        'v': '$cacheVersion',
        'ts': '${DateTime.now().millisecondsSinceEpoch}',
        'n': '${ok.length}',
        for (var k = 0; k < ok.length; k++) ...{
          'index$k': tmps[ok[k]].path,
          'repo$k': repos[ok[k]].url,
          'src$k': repos[ok[k]].id,
        },
      };
      // parse the index (and, when asked, build the models) in the isolate
      var rows = const <AppModel>[];
      if (wantModels) {
        rows = await compute(parseFdroidIndexModels, args);
      } else {
        await compute(parseFdroidIndexCount, args);
      }
      // Swap in the new details file only after parsing succeeded.
      if (await detailsFile.exists()) await detailsFile.delete();
      await newDetails.rename(detailsFile.path);
      // (the list cache + meta file were already written by the isolate)
      return rows;
    } finally {
      for (final f in [...tmps, newDetails]) {
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  /// List-card version of an app (cheap: no long texts).
  static List<AppModel> slimModels(List<Map<String, dynamic>> rows) {
    final recentCutoff = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    final out = <AppModel>[];
    for (final r in rows) {
      final pkg = r['pkg']?.toString() ?? '';
      final apk = r['apk']?.toString() ?? '';
      if (pkg.isEmpty || apk.isEmpty) continue;
      final shot = r['shot']?.toString() ?? '';
      final bytes = (r['size'] as num?)?.toInt() ?? 0;
      final updated = (r['updated'] as num?)?.toInt() ?? 0;
      final added = (r['added'] as num?)?.toInt() ?? 0;
      out.add(AppModel(
        id: idForPackage(pkg),
        name: r['name']?.toString() ?? pkg,
        packageName: pkg,
        description: r['summary']?.toString() ?? '',
        developer: (r['author']?.toString() ?? '').isNotEmpty
            ? r['author'].toString()
            : (r['owner']?.toString() ?? '').isNotEmpty
                ? r['owner'].toString()
                : _srcName(r['src']?.toString()),
        category: (r['cat']?.toString() ?? '').isEmpty ? 'Other' : r['cat'].toString(),
        version: r['vname']?.toString() ?? '',
        versionCode: (r['vcode'] as num?)?.toInt() ?? 1,
        size: _mb(bytes),
        logo: r['icon']?.toString() ?? '',
        screenshots: shot.isEmpty ? const [] : [shot],
        apkUrl: '${_repoOf(r)}$apk',
        isApproved: true,
        isRecent: updated >= recentCutoff || added >= recentCutoff,
        hasAds: r['ads'] == true,
      ));
    }
    return out;
  }

  static const _antiText = {
    'Ads': 'Contains advertising',
    'Tracking': 'Tracks and reports your activity',
    'NonFreeNet': 'Promotes non-free network services',
    'NonFreeAdd': 'Promotes non-free add-ons',
    'NonFreeDep': 'Depends on non-free apps',
    'NonFreeAssets': 'Contains non-free assets',
    'UpstreamNonFree': 'Upstream source is not free',
    'KnownVuln': 'Has known security vulnerabilities',
    'DisabledAlgorithm': 'Signed with a disabled algorithm',
    'NoSourceSince': 'Source code is no longer available',
    'NSFW': 'Contains NSFW content',
  };

  static const _androidNames = {
    19: '4.4', 21: '5.0', 22: '5.1', 23: '6.0', 24: '7.0', 25: '7.1',
    26: '8.0', 27: '8.1', 28: '9', 29: '10', 30: '11', 31: '12', 32: '12L',
    33: '13', 34: '14', 35: '15', 36: '16',
  };

  static String _sdk(int api) =>
      _androidNames.containsKey(api) ? 'Android ${_androidNames[api]} (API $api)' : 'API $api';

  static String _srcName(String? id) {
    for (final r in repos) {
      if (r.id == id) return r.name;
    }
    return repos.first.name;
  }

  static String _repoOf(Map r) {
    final u = r['repo']?.toString() ?? '';
    return u.isEmpty ? repoUrl : u;
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _date(int ms) => ms <= 0
      ? ''
      : DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String().substring(0, 10);

  static String _mb(int bytes) =>
      bytes > 0 ? '${(bytes / 1048576).toStringAsFixed(1)} MB' : '';

  static String _link(String url, [String? label]) {
    final u = url.trim();
    if (u.isEmpty) return '';
    return '<a href="${_esc(u)}">${_esc(label ?? u)}</a>';
  }

  AppModel? _fullModel(Map<String, dynamic> r) {
    final recentCutoff = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    final pkg = r['pkg']?.toString() ?? '';
      final apkName = r['apk']?.toString() ?? '';
      if (pkg.isEmpty || apkName.isEmpty) return null;

      List<String> strs(String k) =>
          (r[k] as List?)?.map((e) => '$e').where((e) => e.isNotEmpty).toList() ??
          const [];
      String str(String k) => r[k]?.toString() ?? '';
      int num0(String k) => (r[k] as num?)?.toInt() ?? 0;

      final bytes = num0('size');
      final anti = strs('anti');
      final updated = num0('updated');
      final added = num0('added');

      // ---- Everything F-Droid knows, as a small HTML block -----------------
      final info = StringBuffer();
      void row(String label, String valueHtml) {
        if (valueHtml.trim().isEmpty) return;
        info.write('<li><b>${_esc(label)}:</b> $valueHtml</li>');
      }

      row('Package', _esc(pkg));
      row('Latest version', _esc('${str('vname')} (${num0('vcode')})'));
      row('License', _esc(str('license')));
      row('Categories', _esc(strs('cats').join(', ')));
      row('Added', _esc(_date(added)));
      row('Last updated', _esc(_date(updated)));
      row('APK size', _esc(_mb(bytes)));
      if (num0('minSdk') > 0) row('Requires', _esc(_sdk(num0('minSdk'))));
      if (num0('targetSdk') > 0) row('Target', _esc(_sdk(num0('targetSdk'))));
      row('Architectures', _esc(strs('abis').join(', ')));
      row('APK SHA-256', _esc(str('sha256')));
      row('Signer SHA-256', _esc(str('signer')));
      row('Website', _link(str('web')));
      row('Source code', _link(str('code')));
      row('Issue tracker', _link(str('issue')));
      row('Changelog', _link(str('changelogUrl')));
      row('Translate', _link(str('translation')));
      for (final d in strs('donate')) {
        row('Donate', _link(d));
      }
      if (str('liberapay').isNotEmpty) {
        row('Liberapay', _link('https://liberapay.com/${str('liberapay')}', str('liberapay')));
      }
      if (str('openCollective').isNotEmpty) {
        row('Open Collective',
            _link('https://opencollective.com/${str('openCollective')}', str('openCollective')));
      }
      row('Bitcoin', _esc(str('bitcoin')));
      row('Repository', _esc(_srcName(str('src'))));
      row(
          'Store page',
          str('src') == 'izzy'
              ? _link('https://apt.izzysoft.de/fdroid/index/apk/$pkg')
              : _link('https://f-droid.org/packages/$pkg/'));

      final desc = StringBuffer();
      if (str('summary').isNotEmpty && str('summary') != str('desc')) {
        desc.write('<p><b>${_esc(str('summary'))}</b></p>');
      }
      desc.write(str('desc'));
      if (anti.isNotEmpty) {
        desc.write('<p><b>Anti-features</b></p><ul>');
        for (final a in anti) {
          desc.write('<li>${_esc(_antiText[a] ?? a)}</li>');
        }
        desc.write('</ul>');
      }
      final perms = strs('perms');
      if (perms.isNotEmpty) {
        desc.write('<p><b>Permissions (${perms.length})</b></p><ul>');
        for (final p in perms) {
          desc.write('<li>${_esc(p)}</li>');
        }
        desc.write('</ul>');
      }
      desc.write('<p><b>Information</b></p><ul>$info</ul>');
      desc.write(
          '<p><i>Source: ${_esc(_srcName(str('src')))} — free &amp; open-source software.</i></p>');

      // ---- Version history (shown by the existing "Version history" tile) --
      final history = <Map<String, dynamic>>[];
      for (final v in (r['history'] as List?) ?? const []) {
        if (v is! Map) continue;
        final bits = <String>[
          if (num0Of(v, 'added') > 0) 'Released ${_date(num0Of(v, 'added'))}',
          if (_mb(num0Of(v, 'size')).isNotEmpty) _mb(num0Of(v, 'size')),
          if (num0Of(v, 'minSdk') > 0) 'Needs ${_sdk(num0Of(v, 'minSdk'))}',
        ];
        final notes = (v['whatsNew'] ?? '').toString().trim();
        history.add({
          'version': '${v['name'] ?? ''}',
          'changelog': [bits.join(' · '), if (notes.isNotEmpty) notes]
              .where((e) => e.isNotEmpty)
              .join('\n'),
          'date': num0Of(v, 'added').toString(),
        });
      }

      // Newest release notes, when F-Droid has them.
      final latestNotes = str('whatsNew');
      final changelog = latestNotes.isNotEmpty
          ? latestNotes
          : (str('changelogUrl').isNotEmpty ? 'Changelog: ${str('changelogUrl')}' : '');

      return AppModel(
        id: idForPackage(pkg),
        name: str('name').isEmpty ? pkg : str('name'),
        packageName: pkg,
        description: desc.toString(),
        developer: str('author').isNotEmpty
            ? str('author')
            : str('owner').isNotEmpty
                ? str('owner')
                : _srcName(str('src')),
        category: str('cat').isEmpty ? 'Other' : str('cat'),
        version: str('vname'),
        versionCode: num0('vcode') == 0 ? 1 : num0('vcode'),
        size: _mb(bytes),
        logo: str('icon'),
        screenshots: strs('shots'),
        apkUrl: '${_repoOf(r)}$apkName',
        changelog: changelog,
        versionHistoryJson: history.isEmpty ? '' : jsonEncode(history),
        isApproved: true,
        isRecent: updated >= recentCutoff || added >= recentCutoff,
        hasAds: anti.contains('Ads'),
      );
  }

  static int num0Of(Map m, String k) => (m[k] as num?)?.toInt() ?? 0;
}

class _CacheModels {
  final int timestamp;
  final List<AppModel> apps;
  const _CacheModels(this.timestamp, this.apps);
}

// ---------------------------------------------------------------------------
// Runs in a background isolate (via compute): top-level, primitives only.
// ---------------------------------------------------------------------------

/// Preferred-locale pick from an F-Droid localized map ({"en-US": ...}).
dynamic _pick(dynamic m) {
  if (m is! Map || m.isEmpty) return null;
  for (final k in const ['en-US', 'en', 'en-GB']) {
    if (m[k] != null) return m[k];
  }
  return m.values.first;
}

/// Main category of an app. Games win over everything else, even when the
/// index lists another category first: a genre ("Puzzle Game") is preferred,
/// then plain "Games", otherwise the first category.
String _mainCategory(dynamic cats) {
  if (cats is! List || cats.isEmpty) return 'Other';
  final list = cats.map((e) => '$e').toList();
  for (final c in list) {
    if (isGameGenre(c)) return c;
  }
  for (final c in list) {
    if (isGameCategory(c)) return c;
  }
  return list.first;
}

/// Account/organisation name from a source-code URL
/// (https://github.com/owner/repo → owner). Used as the developer name when
/// F-Droid has no author for an app, so apps by the same person group together.
String _ownerOf(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || u.pathSegments.isEmpty) return '';
  const hosts = {'github.com', 'gitlab.com', 'codeberg.org', 'bitbucket.org'};
  final host = u.host.toLowerCase().replaceFirst('www.', '');
  if (!hosts.contains(host)) return '';
  final first = u.pathSegments.first.trim();
  return first.length < 2 ? '' : first;
}

String _str(dynamic m) {
  final v = _pick(m);
  return v is String ? v.trim() : '';
}

/// Parses one or more `index-v2.json` files into a slim list (one map per
/// app). Sources are read in priority order; a package already seen in an
/// earlier source is skipped.
List<Map<String, dynamic>> parseFdroidIndex(Map<String, String> args) {
  final n = int.tryParse(args['n'] ?? '1') ?? 1;
  final out = <Map<String, dynamic>>[];
  final seen = <String>{};
  final detailsOut = File(args['details']!).openSync(mode: FileMode.write);
  // Details rows are collected and written in blocks (far fewer tiny disk writes).
  final detailsBuf = StringBuffer();
  var detailsRows = 0;
  void flushDetails() {
    if (detailsBuf.isEmpty) return;
    detailsOut.writeStringSync(detailsBuf.toString());
    detailsBuf.clear();
  }

  // Never run at 100 % of a core: the UI keeps a free core to draw on.
  final pacer = IngestPacer();

  for (var s = 0; s < n; s++) {
    final repo = args['repo$s'] ?? FdroidDatasource.repoUrl;
    final src = args['src$s'] ?? 'fdroid';
    // Streamed: one app record is decoded at a time (the whole file is never in memory).
    try {
      streamIndexPackages(
        args['index$s']!,
        want: (k) => !seen.contains(k),
        onTick: pacer.tick,
        onPackage: (pkgKey, pkgVal) {
    if (pkgVal is! Map) return;
    final meta = pkgVal['metadata'];
    final versions = pkgVal['versions'];
    if (meta is! Map || versions is! Map || versions.isEmpty) return;

    // Newest version = highest versionCode.
    Map? best;
    var bestCode = -1;
    for (final v in versions.values) {
      if (v is! Map) continue;
      final manifest = v['manifest'];
      final file = v['file'];
      if (manifest is! Map || file is! Map || file['name'] is! String) {
        continue;
      }
      final code = (manifest['versionCode'] as num?)?.toInt() ?? 0;
      if (code > bestCode) {
        bestCode = code;
        best = v;
      }
    }
    if (best == null) return;
    final manifest = best['manifest'] as Map;
    final file = best['file'] as Map;

    final name = _str(meta['name']);
    final summary = _str(meta['summary']);
    var desc = _str(meta['description']);
    if (desc.isEmpty) desc = summary;
    if (name.isEmpty) return;

    var icon = '';
    final iconV = _pick(meta['icon']);
    if (iconV is Map && iconV['name'] is String) {
      icon = '$repo${iconV['name']}';
    }

    final shots = <String>[];
    final shotsMeta = meta['screenshots'];
    if (shotsMeta is Map && shotsMeta.isNotEmpty) {
      final group = shotsMeta['phone'] ?? shotsMeta.values.first;
      final list = _pick(group);
      if (list is List) {
        for (final s in list) {
          if (s is Map && s['name'] is String && shots.length < 8) {
            shots.add('$repo${s['name']}');
          }
        }
      }
    }

    final cats = meta['categories'];
    final anti = best['antiFeatures'];

    List<String> names(dynamic l) => l is List
        ? [
            for (final e in l)
              if (e is Map && e['name'] != null) '${e['name']}'.replaceFirst('android.permission.', '')
              else if (e is String) e
          ]
        : <String>[];

    final perms = <String>{
      ...names(manifest['usesPermission']),
      ...names(manifest['usesPermission23']),
    }.toList()
      ..sort();

    final usesSdk = manifest['usesSdk'];
    final minSdk = usesSdk is Map ? (usesSdk['minSdkVersion'] as num?)?.toInt() ?? 0 : 0;
    final targetSdk = usesSdk is Map ? (usesSdk['targetSdkVersion'] as num?)?.toInt() ?? 0 : 0;

    final signer = best['signer'];
    var signerSha = '';
    if (signer is Map && signer['sha256'] is List && (signer['sha256'] as List).isNotEmpty) {
      signerSha = '${(signer['sha256'] as List).first}';
    }

    // Last releases (newest first) for the "Version history" list.
    final all = <Map>[];
    for (final v in versions.values) {
      if (v is Map && v['manifest'] is Map && v['file'] is Map) all.add(v);
    }
    int codeOf(Map v) => ((v['manifest'] as Map)['versionCode'] as num?)?.toInt() ?? 0;
    all.sort((a, b) => codeOf(b).compareTo(codeOf(a)));
    final seenCodes = <int>{};
    final history = <Map<String, dynamic>>[];
    for (final v in all) {
      if (!seenCodes.add(codeOf(v)) || history.length >= 10) continue;
      final mf = v['manifest'] as Map;
      final us = mf['usesSdk'];
      history.add({
        'name': (mf['versionName'] ?? '').toString(),
        'added': (v['added'] as num?)?.toInt() ?? 0,
        'size': ((v['file'] as Map)['size'] as num?)?.toInt() ?? 0,
        'minSdk': us is Map ? (us['minSdkVersion'] as num?)?.toInt() ?? 0 : 0,
        'whatsNew': _str(v['whatsNew']),
      });
    }

    final donate = meta['donate'];
    final nativecode = manifest['nativecode'];

    final row = <String, dynamic>{
      'pkg': pkgKey.toString(),
      'repo': repo,
      'src': src,
      'name': name,
      'summary': summary,
      'desc': desc,
      'icon': icon,
      'shots': shots,
      'cat': _mainCategory(cats),
      'cats': cats is List ? cats.map((e) => '$e').toList() : <String>[],
      'author': (meta['authorName'] ?? '').toString(),
      'owner': _ownerOf((meta['sourceCode'] ?? '').toString()),
      'license': (meta['license'] ?? '').toString(),
      'web': (meta['webSite'] ?? '').toString(),
      'code': (meta['sourceCode'] ?? '').toString(),
      'issue': (meta['issueTracker'] ?? '').toString(),
      'translation': (meta['translation'] ?? '').toString(),
      'changelogUrl': (meta['changelog'] ?? '').toString(),
      'donate': donate is List ? donate.map((e) => '$e').toList() : <String>[],
      'liberapay': (meta['liberapay'] ?? meta['liberapayID'] ?? '').toString(),
      'openCollective': (meta['openCollective'] ?? '').toString(),
      'bitcoin': (meta['bitcoin'] ?? '').toString(),
      'added': (meta['added'] as num?)?.toInt() ?? 0,
      'updated': (meta['lastUpdated'] as num?)?.toInt() ?? 0,
      'vname': (manifest['versionName'] ?? '').toString(),
      'vcode': bestCode,
      'apk': file['name'],
      'size': (file['size'] as num?)?.toInt() ?? 0,
      'sha256': (file['sha256'] ?? '').toString(),
      'signer': signerSha,
      'minSdk': minSdk,
      'targetSdk': targetSdk,
      'abis': nativecode is List ? nativecode.map((e) => '$e').toList() : <String>[],
      'perms': perms,
      'whatsNew': _str(best['whatsNew']),
      'history': history,
      'anti': anti is Map ? anti.keys.map((e) => '$e').toList() : <String>[],
    };
    seen.add(pkgKey.toString());
    detailsBuf.write('${jsonEncode(row)}\n');
    if (++detailsRows % 48 == 0) flushDetails();
    out.add({
      'pkg': row['pkg'],
      'repo': repo,
      'src': src,
      'name': name,
      'summary': summary,
      'icon': icon,
      'shot': shots.isEmpty ? '' : shots.first,
      'cat': row['cat'],
      'author': row['author'],
      'owner': row['owner'],
      'vname': row['vname'],
      'vcode': bestCode,
      'apk': file['name'],
      'size': row['size'],
      'added': row['added'],
      'updated': row['updated'],
      'ads': anti is Map && anti.containsKey('Ads'),
    });
        },
      );
    } catch (_) {
      // an unreadable source is skipped; the others still load
    }
  }

  flushDetails();
  detailsOut.closeSync();
  if (out.isEmpty) {
    throw const FormatException('Unexpected app index format');
  }

  // Recently updated first.
  out.sort((a, b) => (b['updated'] as int).compareTo(a['updated'] as int));

  // Write the list cache here (background isolate) so the UI thread never
  // has to encode thousands of rows.
  final listPath = args['list'];
  if (listPath != null && listPath.isNotEmpty) {
    final ts = int.tryParse(args['ts'] ?? '') ?? 0;
    final dir = File(listPath).parent.path;
    // A reader can be decoding the old cache while a refresh writes a new one.
    // Write to a temp file and swap it in, so a crash never leaves a half file.
    _writeAtomic(
      listPath,
      jsonEncode({
        'v': int.tryParse(args['v'] ?? '') ?? 0,
        'ts': ts,
        'apps': out,
      }),
    );
    _writeAtomic(
      '$dir/fdroid_meta.json',
      jsonEncode({'ts': ts, 'count': out.length}),
    );
  }
  return out;
}

void _writeAtomic(String path, String contents) {
  final tmp = File('$path.${DateTime.now().microsecondsSinceEpoch}.tmp');
  try {
    tmp.writeAsStringSync(contents, flush: true);
    tmp.renameSync(path);
  } catch (_) {
    if (tmp.existsSync()) {
      try {
        tmp.deleteSync();
      } catch (_) {}
    }
    rethrow;
  }
}

/// Parses the downloaded index (writing the caches) and returns only the count (isolate).
int parseFdroidIndexCount(Map<String, String> args) => parseFdroidIndex(args).length;

/// Models from a list-cache file; used by the catalogue worker isolate.
List<AppModel> fdroidModelsFromCacheFile(String path) =>
    _decodeCacheModels(path)?.apps ?? const <AppModel>[];

/// Parses the downloaded index and returns ready-made models (isolate).
List<AppModel> parseFdroidIndexModels(Map<String, String> args) =>
    FdroidDatasource.slimModels(parseFdroidIndex(args));

/// Reads the list cache and builds the models (isolate). Null when missing,
/// from an older format, or unreadable.
_CacheModels? _decodeCacheModels(String path) {
  final m = _decodeCacheFile(path);
  if (m == null || m['apps'] is! List || m['v'] != FdroidDatasource.cacheVersion) {
    return null;
  }
  final rows = (m['apps'] as List).whereType<Map<String, dynamic>>().toList();
  return _CacheModels(
      (m['ts'] as num?)?.toInt() ?? 0, FdroidDatasource.slimModels(rows));
}

/// Reads + decodes the list cache (runs in a background isolate).
Map<String, dynamic>? _decodeCacheFile(String path) {
  try {
    final m = jsonDecode(File(path).readAsStringSync());
    return m is Map<String, dynamic> ? m : null;
  } catch (_) {
    return null;
  }
}

/// Reads one app's full record from the details file (runs in an isolate).
Map<String, dynamic>? findFdroidDetails(Map<String, String> args) {
  final f = File(args['path']!);
  if (!f.existsSync()) return null;
  // Rows are written with "pkg" as the first key.
  final prefix = '{"pkg":${jsonEncode(args['pkg'])},';
  for (final line in f.readAsLinesSync()) {
    if (line.startsWith(prefix)) {
      final m = jsonDecode(line);
      return m is Map ? Map<String, dynamic>.from(m) : null;
    }
  }
  return null;
}
