import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/fdroid_datasource.dart';
import '../../data/models/app_model.dart';
import '../../data/orion/orion_catalog.dart';
import '../utils/providers.dart';
import 'catalog_worker.dart';

/// What the background catalogue pipeline is doing (drives the loading card).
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

final catalogStatusProvider = StateProvider<CatalogStatus>((ref) => const CatalogStatus());

/// Bumped every time the worker re-read the disk caches (screens recompute their slice).
final catalogVersionProvider = StateProvider<int>((ref) => 0);

/// The whole catalogue pipeline, in the order that never competes with the UI:
///   1. wait for the first frame (+ a short idle moment)
///   2. the worker isolate reads whatever is already on disk: Home fills from it
///   3. Orion is refreshed on disk (network + parsing in isolates), worker re-reads
///   4. then F-Droid, the same way
/// Nothing in here ever hands thousands of apps to the UI isolate.
final catalogBootProvider = FutureProvider<void>((ref) async {
  await ref.read(startupIdleProvider.future);
  await _reload(ref);
  unawaited(_refresh(ref));
});

Future<void> _reload(Ref ref) async {
  try {
    final n = await CatalogHub.load();
    final s = ref.read(catalogStatusProvider);
    ref.read(catalogStatusProvider.notifier).state =
        s.copyWith(fdCount: n[0], orionCount: n[1]);
  } catch (_) {}
  ref.read(catalogVersionProvider.notifier).state++;
}

Future<void> _refresh(Ref ref) async {
  void set(CatalogStatus Function(CatalogStatus) f) {
    final n = ref.read(catalogStatusProvider.notifier);
    n.state = f(n.state);
  }

  // Second and later starts: the files on disk are fresh, nothing changed, so there is nothing to
  // re-read. (Before, every start re-read both catalogues and rebuilt Home twice for no reason.)
  var downloaded = false;
  try {
    downloaded = await OrionCatalog.ensureCache();
    if (downloaded) await _reload(ref);
    set((s) => s.copyWith(orionBusy: false, orionError: false));
  } catch (_) {
    set((s) => s.copyWith(orionBusy: false, orionError: s.orionCount == 0));
  }
  if (downloaded) await Future<void>.delayed(const Duration(milliseconds: 900));
  try {
    final fdChanged = await FdroidDatasource().ensureCache(
        onProgress: (p) => ref.read(fdroidProgressProvider.notifier).state = p);
    if (fdChanged) await _reload(ref);
    set((s) => s.copyWith(fdBusy: false, fdError: false));
  } catch (_) {
    set((s) => s.copyWith(fdBusy: false, fdError: s.fdCount == 0));
  }
}

/// Re-runs the refresh (the "Retry" button of the loading card).
void retryCatalog(WidgetRef ref) {
  ref.read(catalogStatusProvider.notifier).state = const CatalogStatus();
  ref.invalidate(catalogBootProvider);
}

/// Home's slice of the big catalogues for one category chip (small result).
final homeFeedProvider =
    FutureProvider.autoDispose.family<HomeFeed, String>((ref, category) async {
  await ref.watch(catalogBootProvider.future);
  ref.watch(catalogVersionProvider);
  final ds = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
  return CatalogHub.home(category, ds);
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
