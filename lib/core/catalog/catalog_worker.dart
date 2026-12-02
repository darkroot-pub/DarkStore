import 'blocklist.dart';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import '../../data/datasources/fdroid_datasource.dart';
import '../state/source_settings.dart';
import '../search/search_engine.dart';
import '../../data/datasources/orion_datasource.dart';
import '../../data/models/app_model.dart';
import '../../data/models/search_config.dart';
import '../../data/orion/orion_catalog.dart';
import '../../data/orion/orion_logic.dart';
import '../../data/orion/orion_models.dart';
import '../../widgets/app_bundles.dart';
import '../../widgets/category_shelves.dart';
import '../utils/app_size.dart';
import '../utils/game_categories.dart';

// ─────────────────────────────────────────────────────────────────────────────
// The big catalogues (F-Droid ~5,800 apps, Orion ~1,200) are NEVER held by the UI
// isolate. One long-lived worker isolate reads their disk caches, keeps the lists in
// its own memory and answers small questions: "what does Home show?", "next 25 apps
// of this shelf", "which of these installed packages are in the catalogues?".
// Only a few dozen apps ever cross to the UI thread, so start-up and scrolling
// stay smooth however large the sources grow.
// ─────────────────────────────────────────────────────────────────────────────

/// Everything Home needs from the big catalogues for one category (small).
class HomeFeed {
  final Map<String, int> counts; // lower-case category -> apps
  final List<String> labels; // category chips, best first
  final List<ShelfData> shelves; // previews only; full lists stay in the worker
  final List<BundleData> bundles;
  final List<OrionCollection> orion; // Orion storefront sections ("All" only)
  final int fdCount;
  final int orionCount;

  /// Cheap fingerprint of everything Home DRAWS from this feed (labels, counts, which apps are in
  /// each preview, Orion sections). Home rebuilds only when it changes, so a background refresh
  /// that brings the same content costs nothing on screen.
  final int signature;
  const HomeFeed({
    this.counts = const {},
    this.labels = const ['All'],
    this.shelves = const [],
    this.bundles = const [],
    this.orion = const [],
    this.fdCount = 0,
    this.orionCount = 0,
    this.signature = 0,
  });
}

/// One page of a shelf / bundle list, with the per-source counts for the chips.
class ListPage {
  final List<AppModel> items;
  final int total;
  final List<int> sourceCounts; // DarkStore, Orion, F-Droid (before filters but after the source tab)
  const ListPage(this.items, this.total, this.sourceCounts);
}

/// Client side: talks to the worker (spawned on first use).
class CatalogHub {
  CatalogHub._();
  static SendPort? _send;
  static Future<void>? _starting;
  static ReceivePort? _rp;
  static final Map<int, Completer<Object?>> _pending = {};
  static int _next = 1;

  static Future<void> _start() {
    final current = _starting;
    if (current != null) return current;
    final starting = _spawnWorker();
    _starting = starting;
    // Keep the original error for current callers, but allow a later retry.
    starting.then((_) {}, onError: (Object e, StackTrace st) {
      if (identical(_starting, starting)) {
        _starting = null;
        _send = null;
        _failPending(e, st);
      }
    });
    return starting;
  }

  static Future<void> _spawnWorker() async {
    final rp = ReceivePort();
    _rp = rp;
    try {
      await Isolate.spawn(_workerMain, rp.sendPort, debugName: 'catalog-worker');
      final ready = Completer<SendPort>();
      rp.listen(
        (m) {
          if (m is SendPort) {
            if (!ready.isCompleted) ready.complete(m);
            return;
          }
          if (m is List && m.length >= 3) {
            final c = _pending.remove(m[0] as int);
            if (c == null || c.isCompleted) return;
            final error = m[2];
            if (error != null) {
              c.completeError(StateError('$error'));
            } else {
              c.complete(m[1]);
            }
          }
        },
        // A hot restart or an isolate crash closes/errors the port. Never
        // leave callers waiting forever on a worker that no longer exists.
        onError: (Object e, StackTrace st) => _workerFailed(rp, e, st),
        onDone: () => _workerFailed(
            rp, StateError('catalog worker stopped'), StackTrace.current),
      );
      _send = await ready.future;
    } catch (e, st) {
      if (identical(_rp, rp)) _rp = null;
      rp.close();
      _send = null;
      _failPending(e, st);
      rethrow;
    }
  }

  static void _workerFailed(ReceivePort rp, Object e, StackTrace st) {
    if (identical(_rp, rp)) {
      _rp = null;
      _send = null;
      _starting = null;
    }
    _failPending(e, st);
  }

  static void _failPending(Object e, StackTrace st) {
    if (_pending.isEmpty) return;
    final waiting = Map<int, Completer<Object?>>.from(_pending);
    _pending.clear();
    for (final c in waiting.values) {
      if (!c.isCompleted) c.completeError(e, st);
    }
  }

  /// True once the worker isolate exists (it starts on first use, never just for an empty catalogue).
  static bool get started => _send != null;

  static Future<Object?> _call(String cmd, Object? arg) async {
    await _start();
    final port = _send;
    if (port == null) throw StateError('catalog worker unavailable');
    final id = _next++;
    final c = Completer<Object?>();
    _pending[id] = c;
    port.send([id, cmd, arg]);
    return c.future;
  }

  /// (Re)reads disk caches inside the worker. Only the source that actually changed is read again
  /// ([fd] / [orion]); the other keeps its in-memory list. Returns [F-Droid apps, Orion apps].
  static Future<List<int>> load({bool fd = true, bool orion = true}) async {
    final fdPath = await FdroidDatasource.listCachePath();
    final orionPath = await OrionCatalog.cachePath();
    final r = await _call('load', [
      fdPath,
      orionPath,
      SourceSettings.fdroid.value,
      SourceSettings.orion.value,
      fd,
      orion,
      SourceBlocklist.current.toList(),
    ]);
    return (r as List).cast<int>();
  }

  /// Home's slice for one category. [source] uses -1 all, 0 DarkStore, 1 Orion,
  /// 2 F-Droid so each source can have its own clearly separated section.
  static Future<HomeFeed> home(String category, List<AppModel> darkStore,
          {int source = -1}) async =>
      await _call('home', [category, darkStore, source]) as HomeFeed;

  static Future<ListPage> page(
    String key, {
    int source = -1, // -1 all, 0 DarkStore, 1 Orion, 2 F-Droid
    int sort = 0, // 0 top (as built), 1 A-Z, 2 rating
    bool adFree = false,
    bool small = false,
    int offset = 0,
    int limit = 25,
  }) async =>
      await _call('page', [key, source, sort, adFree, small, offset, limit]) as ListPage;

  static Future<AppModel?> byId(String id) async =>
      (await _call('byId', id)) as AppModel?;

  static Future<List<AppModel>> byIds(List<String> ids) async =>
      ((await _call('byIds', ids)) as List).cast<AppModel>();

  /// Catalogue apps (Orion / F-Droid) for installed package names.
  static Future<List<AppModel>> byPackages(List<String> pkgs) async =>
      ((await _call('byPkgs', pkgs)) as List).cast<AppModel>();

  /// package -> [versionCode, versionName]; returns Orion then F-Droid apps with a newer build.
  static Future<List<AppModel>> updates(Map<String, List<Object>> installed) async =>
      ((await _call('updates', installed)) as List).cast<AppModel>();

  /// Searches the catalogues inside the worker. [source]: 0 all, 1 DarkStore,
  /// 2 Orion, 3 F-Droid. Only the small result list crosses back to the UI.
  static Future<SearchResult> search(
    String query,
    List<AppModel> darkStore,
    SearchConfig cfg, {
    int source = 0,
    SearchFilters filters = const SearchFilters(),
    SearchSort sort = SearchSort.best,
    Set<String> installed = const {},
  }) async =>
      await _call('search', [
        query,
        darkStore,
        cfg,
        filters,
        sort.index,
        installed.toList(),
        source,
      ]) as SearchResult;

  /// package -> versionName in, Orion catalogue id -> versionName out.
  static Future<Map<String, String>> orionInstalled(Map<String, String> byPackage) async =>
      ((await _call('orionInstalled', byPackage)) as Map).cast<String, String>();
}

// ───────────────────────── worker isolate ─────────────────────────

void _workerMain(SendPort host) {
  final rp = ReceivePort();
  host.send(rp.sendPort);
  final w = _Worker();
  rp.listen((m) {
    final id = m[0] as int;
    try {
      host.send([id, w.handle(m[1] as String, m[2]), null]);
    } catch (e) {
      host.send([id, null, '$e']);
    }
  });
}

class _Worker {
  List<AppModel> _fd = const [];
  List<AppModel> _fdOther = const []; // F-Droid without games (games have their own tab)
  List<OrionApp> _orionApps = const [];
  List<AppModel> _orion = const [];
  List<OrionModule> _modules = const [];
  Map<String, AppModel> _byId = {};
  Map<String, AppModel> _byPkg = {};
  final Map<String, List<AppModel>> _lists = {};

  Object? handle(String cmd, Object? a) {
    switch (cmd) {
      case 'load':
        return _load(a as List);
      case 'home':
        final l = a as List;
        return _home(l[0] as String, (l[1] as List).cast<AppModel>(),
            l.length > 2 ? l[2] as int : -1);
      case 'page':
        return _page(a as List);
      case 'byId':
        return _byId[a as String];
      case 'byIds':
        return [for (final id in (a as List)) if (_byId['$id'] != null) _byId['$id']!];
      case 'byPkgs':
        return [for (final p in (a as List)) if (_byPkg['$p'] != null) _byPkg['$p']!];
      case 'updates':
        return _updates((a as Map).cast<String, List>());
      case 'search':
        return _search(a as List);
      case 'orionInstalled':
        return _orionInstalled((a as Map).cast<String, String>());
    }
    throw ArgumentError('unknown command $cmd');
  }

  List<int> _load(List a) {
    final fdPath = a[0] as String, orPath = a[1] as String;
    final fdOn = a.length > 2 ? a[2] as bool : false, orOn = a.length > 3 ? a[3] as bool : true;
    final reFd = a.length > 4 ? a[4] as bool : true, reOr = a.length > 5 ? a[5] as bool : true;
    // A source that is switched off is dropped from memory and never read from disk.
    // A source that did not change keeps its list (no second read, no second decode).
    if (!fdOn) {
      _fd = const [];
      _fdOther = const [];
    } else if (reFd) {
      _fd = File(fdPath).existsSync() ? fdroidModelsFromCacheFile(fdPath) : const [];
      _fdOther = _fd.where((x) => !isGameCategory(x.category)).toList();
    }
    if (!orOn) {
      _orionApps = const [];
      _modules = const [];
      _orion = const [];
    } else if (reOr) {
      final oc = File(orPath).existsSync() ? readOrionCacheFile(orPath) : null;
      _orionApps = oc?.apps ?? const [];
      _modules = oc?.config?.modules ?? const [];
      _orion = [for (final x in _orionApps) OrionDatasource.toAppModel(x)];
    }
    // Apps the admin hid (list passed in by the host). A change of the list always comes with a full re-read,
    // so dropping them here never loses an app that was unhidden later.
    final blocked = a.length > 6 ? (a[6] as List).cast<String>().toSet() : const <String>{};
    if (blocked.isNotEmpty) {
      bool keep(AppModel x) => !SourceBlocklist.isBlocked(blocked,
          source: x.isOrion ? 'orion' : 'fdroid', pkg: x.packageName, id: x.id);
      _fd = _fd.where(keep).toList();
      _fdOther = _fdOther.where(keep).toList();
      _orion = _orion.where(keep).toList();
      _orionApps = [
        for (final o in _orionApps)
          if (!SourceBlocklist.isBlocked(blocked, source: 'orion', pkg: o.packageName, id: 'orion_${o.id}')) o
      ];
    }
    _byId = {for (final x in _orion) x.id: x};
    for (final x in _fd) {
      _byId.putIfAbsent(x.id, () => x);
    }
    _byPkg = {};
    for (final x in [..._orion, ..._fd]) {
      if (x.packageName.isNotEmpty) _byPkg.putIfAbsent(x.packageName, () => x);
    }
    _lists.clear();
    return [_fd.length, _orion.length];
  }

  /// Runs search where the big lists already live, so the UI never scans or
  /// copies thousands of apps for every keystroke.
  SearchResult _search(List a) {
    final query = a[0] as String;
    final darkStore = (a[1] as List).cast<AppModel>();
    final cfg = a[2] as SearchConfig;
    final filters = a[3] as SearchFilters;
    final sort = SearchSort.values[a[4] as int];
    final installed = (a[5] as List).cast<String>().toSet();
    final source = a[6] as int;
    final apps = <AppModel>[
      if (source == 0 || source == 1) ...darkStore,
      if (source == 0 || source == 2) ..._orion,
      if (source == 0 || source == 3) ..._fd,
    ];
    return SearchEngine.result(apps, query, cfg,
        filters: filters, sort: sort, installed: installed);
  }

  /// Fingerprint of what Home draws (see [HomeFeed.signature]).
  static int _signature(HomeFeed f) {
    var h = Object.hash(f.labels.length, f.fdCount, f.orionCount, f.shelves.length, f.bundles.length);
    for (final l in f.labels) {
      h = Object.hash(h, l, f.counts[l.toLowerCase()] ?? 0);
    }
    for (final s in f.shelves) {
      h = Object.hash(h, s.id, s.title, s.fullCount);
      for (final x in s.preview) {
        h = Object.hash(h, x.id, x.versionCode);
      }
    }
    for (final b in f.bundles) {
      h = Object.hash(h, b.id, b.fullCount);
      for (final x in b.cover) {
        h = Object.hash(h, x.id);
      }
    }
    for (final c in f.orion) {
      h = Object.hash(h, c.id, c.title, c.apps.length, c.bundles.length, c.categoryCards.length);
      for (final x in c.apps.take(12)) {
        h = Object.hash(h, x.id, x.version);
      }
    }
    return h;
  }

  HomeFeed _home(String category, List<AppModel> ds, [int source = -1]) {
    final want = category.toLowerCase();
    bool inCat(AppModel x) => category == 'All'
        ? true
        : (want == 'games'
            ? isGameCategory(x.category)
            : x.category.toLowerCase() == want);

    // Category chips follow the selected source, so an F-Droid tab does not
    // advertise categories that only exist in Orion or DarkStore.
    final countLists = switch (source) {
      0 => [ds],
      1 => [_orion],
      2 => [_fdOther],
      _ => [ds, _orion, _fdOther],
    };
    final seenIds = <String>{};
    final counts = <String, int>{};
    final labels = <String>['All'];
    final seen = <String>{'all'};
    var total = 0, games = 0;
    for (final list in countLists) {
      for (final x in list) {
        if (!seenIds.add(x.id)) continue;
        total++;
        final c = x.category.trim();
        final key = c.toLowerCase();
        if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
        if (isGameCategory(x.category)) games++;
        if (c.isNotEmpty && !isGameGenre(c) && seen.add(key)) labels.add(c);
      }
    }
    counts['all'] = total;
    counts['games'] = games;
    if (games > 0 && seen.add('games')) labels.add('Games');
    labels.sort((x, y) {
      if (x.toLowerCase() == 'all') return -1;
      if (y.toLowerCase() == 'all') return 1;
      final byCount = (counts[y.toLowerCase()] ?? 0).compareTo(counts[x.toLowerCase()] ?? 0);
      return byCount != 0 ? byCount : x.toLowerCase().compareTo(y.toLowerCase());
    });

    var dsC = ds.where((x) => !x.isFdroid && !x.isOrion && inCat(x)).toList();
    var orC = _orion.where(inCat).toList();
    var fdC = _fdOther.where(inCat).toList();
    // only the chosen source's apps reach the shelves for this feed
    if (source == 0) {
      orC = const <AppModel>[];
      fdC = const <AppModel>[];
    } else if (source == 1) {
      dsC = const <AppModel>[];
      fdC = const <AppModel>[];
    } else if (source == 2) {
      dsC = const <AppModel>[];
      orC = const <AppModel>[];
    }

    List<ShelfData> shelves;
    var bundles = <BundleData>[];
    if (source == 0) {
      // The DarkStore page is built from DarkStore's own shelves in Home; the generated
      // catalogue shelves / bundles belong to Orion and F-Droid only (nothing is computed here).
      shelves = const <ShelfData>[];
    } else if (category == 'All') {
      shelves = mixShelves(
        buildCategoryShelves(ds: dsC, orion: orC, fd: fdC),
        buildThemedShelves(ds: dsC, orion: orC, fd: fdC),
      );
      bundles = buildBundles(ds: dsC, orion: orC, fd: fdC);
    } else {
      shelves = buildSourceShelves(category, ds: dsC, orion: orC, fd: fdC);
    }

    // full lists stay here; Home gets previews + a key to read them page by page
    final light = <ShelfData>[];
    for (final s in shelves) {
      final key = '$category|${s.id}';
      _lists[key] = s.full;
      light.add(ShelfData(s.id, s.title, s.preview, const [],
          subtitle: s.subtitle, listKey: key, fullCount: s.full.length));
    }
    final lightBundles = <BundleData>[];
    for (final b in bundles) {
      final key = 'bundle|${b.id}';
      _lists[key] = b.full;
      lightBundles.add(BundleData(b.id, b.title, b.description, b.badge, b.seed,
          b.cover, const [],
          listKey: key, fullCount: b.full.length));
    }

    final feed = HomeFeed(
      counts: counts,
      labels: labels,
      shelves: light,
      bundles: lightBundles,
      orion: category == 'All' &&
              (source == -1 || source == 1) &&
              _orionApps.isNotEmpty
          ? buildStorefront(_orionApps, modules: _modules)
          : const [],
      fdCount: _fd.length,
      orionCount: _orion.length,
    );
    return HomeFeed(
      counts: feed.counts,
      labels: feed.labels,
      shelves: feed.shelves,
      bundles: feed.bundles,
      orion: feed.orion,
      fdCount: feed.fdCount,
      orionCount: feed.orionCount,
      signature: _signature(feed),
    );
  }

  static int _srcOf(AppModel x) => x.isFdroid ? 2 : (x.isOrion ? 1 : 0);

  ListPage _page(List a) {
    final all = _lists[a[0] as String] ?? const <AppModel>[];
    final src = a[1] as int, sort = a[2] as int;
    final adFree = a[3] as bool, small = a[4] as bool;
    final offset = a[5] as int, limit = a[6] as int;

    final counts = [0, 0, 0];
    for (final x in all) {
      counts[_srcOf(x)]++;
    }
    var list = all.where((x) {
      if (src >= 0 && _srcOf(x) != src) return false;
      if (adFree && x.hasAds) return false;
      if (small) {
        final mb = AppSize.parse(x.size)?.mb;
        if (mb == null || mb > 25) return false;
      }
      return true;
    }).toList();
    if (sort == 1) {
      list.sort((x, y) => x.name.toLowerCase().compareTo(y.name.toLowerCase()));
    } else if (sort == 2) {
      list.sort((x, y) {
        final c = y.rating.compareTo(x.rating);
        return c != 0 ? c : x.name.toLowerCase().compareTo(y.name.toLowerCase());
      });
    }
    final end = (offset + limit).clamp(0, list.length);
    return ListPage(
        offset >= list.length ? const [] : list.sublist(offset, end), list.length, counts);
  }

  List<AppModel> _updates(Map<String, List> installed) {
    final out = <AppModel>[];
    final seen = <String>{};
    for (final o in _orionApps) {
      final i = installed[o.packageName];
      if (i == null) continue;
      if (hasAvailableUpdate(o, '${i[1]}')) {
        final m = _byId['${OrionDatasource.idPrefix}${o.id}'];
        if (m != null && seen.add(m.packageName)) out.add(m);
      }
    }
    for (final x in _fd) {
      final i = installed[x.packageName];
      if (i == null) continue;
      final code = i[0] is num ? (i[0] as num).toInt() : 0;
      if (x.versionCode > code && seen.add(x.packageName)) out.add(x);
    }
    return out;
  }

  Map<String, String> _orionInstalled(Map<String, String> byPackage) {
    final out = <String, String>{};
    for (final o in _orionApps) {
      final v = byPackage[o.packageName];
      if (o.packageName.isNotEmpty && v != null) out[o.id] = v;
    }
    return out;
  }
}
