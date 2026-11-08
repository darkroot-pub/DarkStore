import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/providers.dart';
import '../../../data/datasources/orion_datasource.dart';
import '../../../data/orion/orion_models.dart';
import '../../../data/repositories/download_repository.dart';
import '../../unlock/presentation/widgets/unlock_sheet.dart';

/// Starts an Orion download straight from a list row: the same path the
/// details page uses (rewarded-ad unlock if the app needs it, then the
/// repository, which keeps downloading even if the screen is closed).
Future<void> orionDownload(
    BuildContext context, WidgetRef ref, OrionApp orion) async {
  final app = OrionDatasource.toAppModel(orion);
  final repo = ref.read(downloadRepositoryProvider);
  if (repo.isBusy(app.id)) return;
  if (!await ensureUnlocked(context, ref, app)) return;
  if (!context.mounted || repo.isBusy(app.id)) return;
  try {
    await repo.startDownload(app);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(DownloadRepository.friendlyError(e))),
      );
    }
  }
}

/// Hands a finished download to the system installer.
Future<void> orionInstall(
    BuildContext context, WidgetRef ref, OrionApp orion) async {
  try {
    await ref
        .read(downloadRepositoryProvider)
        .installApk(OrionDatasource.toAppModel(orion).id);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(DownloadRepository.friendlyError(e))),
      );
    }
  }
}
