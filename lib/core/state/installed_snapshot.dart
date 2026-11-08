import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/download_repository.dart';
import '../services/install_status_service.dart';
import '../utils/providers.dart';

/// package name -> installed version for the WHOLE phone, read in one native
/// call (off the UI thread). Every "is it installed / has an update" check in
/// the app uses this instead of asking the phone app by app.
/// Refreshes when the app returns to the front and after installs finish.
final installedSnapshotProvider =
    FutureProvider<Map<String, InstalledPackageInfo>>((ref) async {
  final life = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(life.dispose);
  ref.watch(downloadRepositoryProvider.select((r) => r.tasks.values
      .where((t) =>
          t.status == DownloadStatus.completed ||
          t.status == DownloadStatus.installing)
      .length));
  return InstallStatusService.getAllInstalled();
});
