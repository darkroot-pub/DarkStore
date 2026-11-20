import 'package:flutter/material.dart';
import '../../../../widgets/app_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/install_status_service.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/catalog/catalog_worker.dart';
import '../../../../core/state/updates_providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../core/utils/providers.dart';
import '../../../../navigation/app_router.dart' show ActiveBranch;
import '../../../../data/repositories/download_repository.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/error_view.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/tappable.dart';
import '../../../../core/errors/app_error.dart';

/// A store app that is installed on this phone, with its installed version.
class InstalledEntry {
  final AppModel app;
  final InstalledPackageInfo info;
  final bool hasUpdate;
  const InstalledEntry(this.app, this.info, this.hasUpdate);
}

/// Every installed app that any source (DarkStore, Orion, F-Droid) knows,
/// updates first. Built from one phone-wide snapshot, so it stays fast.
final installedEntriesProvider =
    FutureProvider.autoDispose<List<InstalledEntry>>((ref) async {
  final installed = await ref.watch(installedSnapshotProvider.future);
  if (installed.isEmpty) return const [];
  final updates = await ref.watch(allUpdatesProvider.future);
  final updateByPkg = {for (final a in updates) a.packageName: a};
  final dsAll = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];

  // DarkStore apps from memory; Orion / F-Droid apps for the installed packages are
  // looked up in the catalogue worker (the big lists never reach the UI thread).
  await ref.watch(catalogBootProvider.future);
  ref.watch(catalogVersionProvider);
  final others = await CatalogHub.byPackages(installed.keys.toList());

  final ds = <AppModel>[], orion = <AppModel>[], fd = <AppModel>[];
  for (final a in dsAll) {
    if (!a.isFdroid && !a.isOrion && a.packageName.isNotEmpty && installed.containsKey(a.packageName)) {
      ds.add(a);
    }
  }
  for (final a in others) {
    (a.isFdroid ? fd : orion).add(a);
  }
  final seen = <String>{};
  final list = <InstalledEntry>[];
  for (final a in [...ds, ...orion, ...fd]) {
    if (!seen.add(a.packageName)) continue;
    final up = updateByPkg[a.packageName];
    list.add(InstalledEntry(up ?? a, installed[a.packageName]!, up != null));
  }
  list.sort((a, b) {
    if (a.hasUpdate != b.hasUpdate) return a.hasUpdate ? -1 : 1;
    return a.app.name.toLowerCase().compareTo(b.app.name.toLowerCase());
  });
  return list;
});

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});
  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  /// -1 all, 0 DarkStore, 1 Orion, 2 F-Droid
  int _src = -1;

  static int _srcOf(AppModel a) => a.isFdroid ? 2 : (a.isOrion ? 1 : 0);

  @override
  void initState() {
    super.initState();
    ref.read(downloadRepositoryProvider).restoreCompleted();
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack builds this branch while Home is still loading. Defer the
    // installed-package snapshot until the user actually opens Library.
    if (!ActiveBranch.isActive(context, 2)) return const SizedBox.shrink();

    final repo = ref.watch(downloadRepositoryProvider);
    ref.watch(languageProvider);
    final allInstalled =
        ref.watch(installedEntriesProvider).valueOrNull ?? const <InstalledEntry>[];
    // small lookup for the download rows: DarkStore apps + the installed apps
    final idx = <String, AppModel>{
      for (final a in ref.watch(appsProvider).valueOrNull ?? const <AppModel>[]) a.id: a,
      for (final e in allInstalled) e.app.id: e.app,
    };
    final counts = [0, 0, 0];
    for (final e in allInstalled) {
      counts[_srcOf(e.app)]++;
    }
    final installed = _src < 0
        ? allInstalled
        : allInstalled.where((e) => _srcOf(e.app) == _src).toList();
    final tasks = repo.tasks.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StoreHeader(
                onNotifications: () => context.push('/notifications'),
                onSettings: () => context.push('/settings'),
                onProfile: () => context.go('/profile'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  ref.tr('nav_Library'),
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  tr('lib_sub'),
                  style: TextStyle(color: Pal.sub, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              if (allInstalled.isNotEmpty)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _srcChip('All', -1, allInstalled.length),
                      if (counts[0] > 0) _srcChip('DarkStore', 0, counts[0]),
                      if (counts[1] > 0) _srcChip('Orion', 1, counts[1]),
                      if (counts[2] > 0) _srcChip('F-Droid', 2, counts[2]),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: tasks.isEmpty && installed.isEmpty
                    ? EmptyView(
                        message: tr('lib_empty'),
                        icon: Icons.library_books_outlined,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                        itemCount: installed.length + tasks.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          if (i < installed.length) {
                            return _installedTile(installed[i]);
                          }
                          final t = tasks[i - installed.length];
                          final libApp = idx[t.appId];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Pal.surface,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AppIcon(
                                        url: libApp?.logo ?? '',
                                        size: 46,
                                        radius: 10),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                          libApp?.name ?? t.appName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  t.status == DownloadStatus.completed
                                      ? tr('lib_ready')
                                      : t.status.name,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: t.status == DownloadStatus.completed
                                        ? const Color(0xFF00B894)
                                        : Pal.sub,
                                  ),
                                ),
                                if (t.status == DownloadStatus.downloading) ...[
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(
                                    value: t.progress > 0 ? t.progress : null,
                                    borderRadius: BorderRadius.circular(4),
                                    color: Pal.accent,
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    if (t.status == DownloadStatus.completed)
                                      ElevatedButton(
                                        onPressed: () async {
                                          try {
                                            await repo.installApk(t.appId);
                                          } catch (e) {
                                            if (mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content: Text(friendly(e))));
                                            }
                                          }
                                        },
                                        child: Text(tr('install')),
                                      ),
                                    const Spacer(),
                                    IconButton(tooltip: 'Delete', 
                                      onPressed: () async {
                                        await repo.deleteDownload(t.appId);
                                        if (!mounted) return;
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.delete_outline),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _srcChip(String label, int value, int count) {
    final on = _src == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tappable(
      radius: BorderRadius.circular(20), selected: on,
      onTap: () => setState(() => _src = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Pal.accent : Pal.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? Pal.accent : Pal.line),
        ),
        child: Text('$label  $count',
            style: TextStyle(
                color: on ? Colors.white : Pal.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      ),
    ));
  }

  Widget _installedTile(InstalledEntry e) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(16),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: AppIcon(url: e.app.logo, size: 46, radius: 10, name: e.app.name),
        title: Text(e.app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            '${e.app.isFdroid ? 'F-Droid' : (e.app.isOrion ? 'Orion' : 'DarkStore')} · ' +
                (e.hasUpdate
                    ? 'v${e.info.versionName} → v${e.app.version}'
                    : 'v${e.info.versionName} · ${tr('lib_installed')}')),
        trailing: e.hasUpdate
            ? FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Pal.accent),
                onPressed: () => context.push('/app/${e.app.id}'),
                child: Text(tr('update_btn')),
              )
            : OutlinedButton(
                onPressed: () async {
                  try {
                    await const MethodChannel('com.darkstore.darkroot/packages')
                        .invokeMethod('launchApp',
                            {'packageName': e.app.packageName});
                  } catch (err) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(friendly(err))));
                    }
                  }
                },
                child: Text(L10n.get('open', ref.read(languageProvider))),
              ),
        onTap: () => context.push('/app/${e.app.id}'),
      ),
    );
  }
}
