import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/fdroid_datasource.dart';
import '../../data/models/app_model.dart';
import '../../data/orion/orion_catalog.dart';
import '../state/source_blocklist_providers.dart';
import '../state/source_settings.dart';
import 'blocklist.dart';
import '../utils/providers.dart';
import 'catalog_worker.dart';
import 'ingest_gate.dart';
import 'source_purge.dart';

/// What the background catalogue pipeline is doing. Nothing in Home shows it any more (the
/// catalogue loads silently); Settings uses it for the small status line under each source.
class CatalogStatus {
  final bool orionBusy;
  final bool fdBusy;
  final bool orionError;
  final bool fdError;
  final int orionCount;
  final int fdCount;
  const CatalogStatus({
    this.orionBusy = true,
    this.fdBusy = true,
    this.orionError = false,
    this.fdError = false,
    this.orionCount = 0,
    this.fdCount = 0,
  });
  bool get busy => orionBusy || fdBusy;

  CatalogStatus copyWith({
    bool? orionBusy,
    bool? fdBusy,
    bool? orionError,
    bool? fdError,
    int? orionCount,
    int? fdCount,
  }) =>
      CatalogStatus(
        orionBusy: orionBusy ?? this.orionBusy,
        fdBusy: fdBusy ?? this.fdBusy,
        orionError: orionError ?? this.orionError,
        fdError: fdError ?? this.fdError,
        orionCount: orionCount ?? this.orionCount,
        fdCount: fdCount ?? this.fdCount,
      );
}

/// A switched-off source never shows as "loading".
CatalogStatus _initialStatus() => CatalogStatus(
      orionBusy: SourceSettings.orion.value,
      fdBusy: SourceSettings.fdroid.value,
    );

final catalogStatusProvider = StateProvider<CatalogStatus>((ref) => _initialStatus());

/// Bumped every time the worker re-read the disk caches (screens recompute their slice).
final catalogVersionProvider = StateProvider<int>((ref) => 0);

/// Which run of the pipeline is current. A settings switch or Retry starts a new run; the old
/// run notices at its next step and stops instead of touching state that no longer belongs to it.
int _gen = 0;
Timer? _bumpTimer;

/// Tells the screens "the catalogue changed". The first one goes out at once (Home fills),
/// later ones are merged: two sources finishing a few seconds apart cause ONE recompute, not two.
void _bump(Ref ref, {bool now = false, int? gen}) {
  final run = gen ?? _gen;
  void fire() {
    // A newer run may have replaced this one while the timer was pending.
    if (run != _gen) return;
    _bumpTimer = null;
    try {
      ref.read(catalogVersionProvider.notifier).state++;
    } catch (_) {
      // the provider was disposed meanwhile (a newer run replaced it)
    }
  }

  _bumpTimer?.cancel();
  if (now) {
    fire();
  } else {
    _bumpTimer = Timer(const Duration(milliseconds: 600), fire);
  }
}

/// The whole catalogue pipeline, in the order that never competes with the UI:
///   1. wait for the first frame (+ a short idle moment)
///   2. the worker isolate reads whatever is already on disk: Home fills from it at once
///   3. when the screen is calm, Orion is refreshed on disk (network + parsing in isolates);
///      only Orion's list is re-read by the worker
///   4. when the screen is calm again, F-Droid the same way (streamed, paced parser)
/// Nothing in here ever hands thousands of apps to the UI isolate, and nothing is shown to the
/// user while it runs: the catalogue grows silently and Home fades new shelves in.
final catalogBootProvider = FutureProvider<void>((ref) async {
  final gen = ++_gen;
  // The admin's "hide these apps" list. The saved copy was read at start-up; the live copy keeps it current: when it
  // really changed, the worker re-reads both sources (a hidden app disappears, an unhidden one comes back).
  ref.listen<AsyncValue<List<Map<String, dynamic>>>>(sourceBlocklistProvider, (prev, next) {
    final items = next.valueOrNull;
    if (items == null) return;
    final t = SourceBlocklist.tokens(items);
    if (!SourceBlocklist.changed(t, SourceBlocklist.current)) return;
    SourceBlocklist.current = t;
    unawaited(SourceBlocklist.saveCached(items));
    ref.read(blockedTokensProvider.notifier).state = t;
    unawaited(_reload(ref, now: true));
  });
  await ref.read(startupIdleProvider.future);
  if (gen != _gen) return;
  await _reload(ref, now: true, gen: gen);
  if (gen != _gen) return;
  unawaited(_refresh(ref, gen));
});

Future<void> _reload(Ref ref,
    {bool fd = true, bool orion = true, bool now = false, int? gen}) async {
  final run = gen ?? _gen;
  // Both sources off and the worker never started: there is nothing to read, so do not even start it.
  if (!SourceSettings.orion.value && !SourceSettings.fdroid.value && !CatalogHub.started) {
    final s = ref.read(catalogStatusProvider);
    ref.read(catalogStatusProvider.notifier).state = s.copyWith(fdCount: 0, orionCount: 0);
    _bump(ref, now: true, gen: run);
    return;
  }
  try {
    final n = await CatalogHub.load(fd: fd, orion: orion);
    if (run != _gen) return;
    final s = ref.read(catalogStatusProvider);
    ref.read(catalogStatusProvider.notifier).state =
        s.copyWith(fdCount: n[0], orionCount: n[1]);
  } catch (_) {}
  _bump(ref, now: now, gen: run);
}

Future<void> _refresh(Ref ref, int gen) async {
  bool live() => gen == _gen;
  void set(CatalogStatus Function(CatalogStatus) f) {
    if (!live()) return;
    final n = ref.read(catalogStatusProvider.notifier);
    n.state = f(n.state);
  }

  // Orion ----------------------------------------------------------------------------------
  if (SourceSettings.orion.value) {
    try {
      await IngestGate.calm();
      if (!live()) return;
      final downloaded = await OrionCatalog.ensureCache();
      if (!live()) return;
      if (!SourceSettings.orion.value) {
        unawaited(purgeOrionData()); // switched off while it was downloading
        return;
      }
      // Fresh files on disk need no re-read; only a real download does (and only Orion's list).
      if (downloaded) await _reload(ref, fd: false, gen: gen);
      set((s) => s.copyWith(orionBusy: false, orionError: false));
    } catch (_) {
      set((s) => s.copyWith(orionBusy: false, orionError: s.orionCount == 0));
    }
  } else {
    set((s) => s.copyWith(orionBusy: false, orionError: false, orionCount: 0));
    unawaited(purgeOrionData()); // nothing of a switched-off source stays on the phone
  }
  if (!live()) return;

  // F-Droid --------------------------------------------------------------------------------
  if (!SourceSettings.fdroid.value) {
    // Off (the default): no download, no parsing, nothing in memory, no files left.
    set((s) => s.copyWith(fdBusy: false, fdError: false, fdCount: 0));
    unawaited(purgeFdroidData());
    return;
  }
  try {
    await IngestGate.calm();
    if (!live()) return;
    final fdChanged = await FdroidDatasource().ensureCache(
        onProgress: (p) {
          // A cancelled/obsolete run must not write progress for the current one.
          if (live()) ref.read(fdroidProgressProvider.notifier).state = p;
        });
    if (!live()) return;
    if (!SourceSettings.fdroid.value) {
      unawaited(purgeFdroidData()); // switched off while it was downloading
      return;
    }
    if (fdChanged) await _reload(ref, orion: false, gen: gen);
    set((s) => s.copyWith(fdBusy: false, fdError: false));
  } catch (_) {
    set((s) => s.copyWith(fdBusy: false, fdError: s.fdCount == 0));
  }
}

/// Re-runs the pipeline (settings switch, or a Retry button).
void retryCatalog(WidgetRef ref) {
  ref.read(catalogStatusProvider.notifier).state = _initialStatus();
  ref.invalidate(catalogBootProvider);
}

/// Settings switch: saves the choice, then re-runs the pipeline so only the sources that are ON are
/// loaded (turning one off also drops it from memory at once).
Future<void> setSourceEnabled(WidgetRef ref, {bool? orion, bool? fdroid}) async {
  if (orion != null) {
    await SourceSettings.setOrion(orion);
    ref.read(orionEnabledProvider.notifier).state = orion;
    if (!orion) await purgeOrionData();
  }
  if (fdroid != null) {
    await SourceSettings.setFdroid(fdroid);
    ref.read(fdroidEnabledProvider.notifier).state = fdroid;
    if (!fdroid) await purgeFdroidData();
  }
  retryCatalog(ref);
}

/// Home's slice of the big catalogues for one category and one source (small result).
/// Source ids match [CatalogHub.home]: -1 all, 0 DarkStore, 1 Orion, 2 F-Droid.
final homeFeedProvider = FutureProvider.autoDispose
    .family<HomeFeed, ({String category, int source})>((ref, key) async {
  await ref.watch(catalogBootProvider.future);
  ref.watch(catalogVersionProvider);
  final ds = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
  return CatalogHub.home(key.category, ds, source: key.source);
});

/// Saved-for-later apps: DarkStore ones from memory, the rest from the worker.
final savedAppsProvider =
    FutureProvider.autoDispose.family<List<AppModel>, List<String>>((ref, ids) async {
  if (ids.isEmpty) return const [];
  final ds = {
    for (final a in ref.watch(appsProvider).valueOrNull ?? const <AppModel>[]) a.id: a
  };
  final rest = ids.where((i) => !ds.containsKey(i)).toList();
  var found = <AppModel>[];
  if (rest.isNotEmpty) {
    await ref.watch(catalogBootProvider.future);
    ref.watch(catalogVersionProvider);
    found = await CatalogHub.byIds(rest);
  }
  final other = {for (final a in found) a.id: a};
  return [
    for (final id in ids)
      if (ds[id] != null) ds[id]! else if (other[id] != null) other[id]!
  ];
});
