import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog/catalog_providers.dart';
import '../../../core/catalog/catalog_worker.dart';
import '../../../core/state/installed_snapshot.dart';
import '../../../core/utils/providers.dart';
import '../../../data/orion/orion_logic.dart';
import '../../../data/orion/orion_models.dart';
import '../../../data/repositories/download_repository.dart';

/// catalogue id -> installed versionName, for Orion apps that are on the phone.
final orionInstalledProvider = FutureProvider<Map<String, String>>((ref) async {
  // Back from the system installer (or Settings): settle finished installs and
  // rescan, so "Update" disappears and the badge flips without reopening.
  final life = AppLifecycleListener(onResume: () {
    final repo = ref.read(downloadRepositoryProvider);
    for (final e in repo.tasks.entries.toList()) {
      if (e.value.status == DownloadStatus.installing) repo.settleInstall(e.key);
    }
    ref.invalidateSelf();
  });
  ref.onDispose(life.dispose);
  // re-scan whenever a download/install finishes
  ref.watch(downloadRepositoryProvider.select((r) => r.tasks.values
      .where((t) =>
          t.status == DownloadStatus.completed ||
          t.status == DownloadStatus.installing)
      .length));
  // one native call for the whole phone; the catalogue worker matches the packages
  // (the UI isolate never needs the whole Orion catalogue just to show a badge)
  final snap = await ref.watch(installedSnapshotProvider.future);
  await ref.watch(catalogBootProvider.future);
  ref.watch(catalogVersionProvider);
  return CatalogHub.orionInstalled({
    for (final e in snap.entries) e.key: e.value.versionName,
  });
});

/// Apps with a newer release than the installed build.
final orionUpdatesProvider = Provider<List<OrionApp>>((ref) {
  final installed = ref.watch(orionInstalledProvider).valueOrNull;
  final d = ref.watch(orionCatalogProvider).valueOrNull;
  if (installed == null || d == null) return const [];
  return [
    for (final a in d.apps)
      if (installed[a.id] != null && hasAvailableUpdate(a, installed[a.id]))
        a
  ];
});

enum OrionCardState { none, installed, update, downloading, ready }

/// Install state of one app as Orion shows it on the icon.
(OrionCardState, double) orionCardState(WidgetRef ref, OrionApp app) {
  final task = ref.watch(downloadRepositoryProvider
      .select((r) => r.tasks[app.appId]));
  if (task != null) {
    switch (task.status) {
      case DownloadStatus.queued:
      case DownloadStatus.downloading:
      case DownloadStatus.verifying:
        return (OrionCardState.downloading, task.progress);
      case DownloadStatus.completed:
      case DownloadStatus.installing:
        // installed or not is decided below
        break;
      default:
        break;
    }
  }
  final installed = ref.watch(orionInstalledProvider
      .select((a) => a.valueOrNull?[app.id]));
  if (installed != null && installed.isNotEmpty) {
    return hasAvailableUpdate(app, installed)
        ? (OrionCardState.update, 0)
        : (OrionCardState.installed, 0);
  }
  if (task != null &&
      (task.status == DownloadStatus.completed ||
          task.status == DownloadStatus.installing)) {
    return (OrionCardState.ready, 1);
  }
  return (OrionCardState.none, 0);
}
