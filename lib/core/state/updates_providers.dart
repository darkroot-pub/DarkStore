import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_model.dart';
import '../catalog/catalog_providers.dart';
import '../catalog/catalog_worker.dart';
import '../services/install_status_service.dart';
import '../utils/providers.dart';
import 'installed_snapshot.dart';

export 'installed_snapshot.dart' show installedSnapshotProvider;

/// Installed apps that have a newer build in ANY source, ordered
/// DarkStore -> Orion -> F-Droid (an app in several sources is listed once).
/// DarkStore apps (a few dozen) are checked here; Orion and F-Droid are checked by
/// the catalogue worker, so the big lists never reach the UI isolate.
final allUpdatesProvider = FutureProvider<List<AppModel>>((ref) async {
  final installed = await ref.watch(installedSnapshotProvider.future);
  if (installed.isEmpty) return const [];
  final ds = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];

  final seen = <String>{};
  final out = <AppModel>[];
  void add(AppModel a) {
    if (a.packageName.isNotEmpty && seen.add(a.packageName)) out.add(a);
  }

  for (final a in ds) {
    if (a.isFdroid || a.isOrion) continue;
    final i = installed[a.packageName];
    if (i == null) continue;
    if (await InstallStatusService.isUpdateAvailable(
        packageName: a.packageName,
        storeVersionCode: a.versionCode,
        storeVersionName: a.version,
        installed: i)) {
      add(a);
    }
  }

  await ref.watch(catalogBootProvider.future);
  ref.watch(catalogVersionProvider);
  final others = await CatalogHub.updates({
    for (final e in installed.entries) e.key: [e.value.versionCode, e.value.versionName],
  });
  others.forEach(add);
  return out;
});
