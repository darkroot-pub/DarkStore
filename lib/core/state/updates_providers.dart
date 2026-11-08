import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/orion_datasource.dart';
import '../../data/models/app_model.dart';
import '../../features/orion/state/orion_state.dart';
import '../services/install_status_service.dart';
import '../utils/providers.dart';
import 'installed_snapshot.dart';

export 'installed_snapshot.dart' show installedSnapshotProvider;

/// Installed apps that have a newer build in ANY source, ordered
/// DarkStore -> Orion -> F-Droid (an app in several sources is listed once).
final allUpdatesProvider = FutureProvider<List<AppModel>>((ref) async {
  final installed = await ref.watch(installedSnapshotProvider.future);
  if (installed.isEmpty) return const [];
  final orionUpdates = ref.watch(orionUpdatesProvider); // decided by Orion's own rules
  final index = ref.watch(appIndexProvider);

  final ds = <AppModel>[], fd = <AppModel>[];
  for (final a in index.values) {
    if (a.packageName.isEmpty || !installed.containsKey(a.packageName)) continue;
    if (a.isOrion) continue; // Orion apps come from orionUpdates below
    (a.isFdroid ? fd : ds).add(a);
  }

  final seen = <String>{};
  final out = <AppModel>[];
  void add(AppModel a) {
    if (a.packageName.isNotEmpty && seen.add(a.packageName)) out.add(a);
  }

  for (final a in ds) {
    final i = installed[a.packageName]!;
    if (await InstallStatusService.isUpdateAvailable(
        packageName: a.packageName,
        storeVersionCode: a.versionCode,
        storeVersionName: a.version,
        installed: i)) {
      add(a);
    }
  }
  // Orion: its AppModel ids carry the "orion_" prefix, so convert the catalogue
  // entry instead of comparing raw ids.
  for (final o in orionUpdates) {
    add(OrionDatasource.toAppModel(o));
  }
  for (final a in fd) {
    final i = installed[a.packageName]!;
    if (a.versionCode > i.versionCode) add(a);
  }
  return out;
});
