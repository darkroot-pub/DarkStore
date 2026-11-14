import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/providers.dart';
import '../data/models/app_model.dart';
import '../data/models/update_config.dart';
import '../data/repositories/download_repository.dart';
import '../core/errors/app_error.dart';

const _kSelfId = 'darkstore_self_update';

/// In-app update, like installing any other app from the store: tap Update, the APK downloads
/// right here with a progress bar, then the Android installer opens. No browser, no redirect.
/// The link can be Google Drive, a GitHub release, Dropbox, MediaFire or a direct link.
class UpdateDialog extends ConsumerStatefulWidget {
  final UpdateConfig cfg;
  const UpdateDialog({super.key, required this.cfg});
  @override
  ConsumerState<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<UpdateDialog> {
  String? error;
  bool _starting = false;
  late final AppModel self = AppModel(id: _kSelfId, name: 'DarkStore', packageName: 'com.darkstore.darkroot', apkUrl: widget.cfg.apkDownloadUrl);

  String _msg(Object e) => friendly(e);

  Future<void> _go() async {
    final repo = ref.read(downloadRepositoryProvider);
    setState(() {
      error = null;
      _starting = true;
    });
    try {
      await repo.startDownload(self);
      final t = repo.getTask(_kSelfId);
      if (t != null && t.status == DownloadStatus.completed) await _install();
    } catch (e) {
      if (mounted) setState(() => error = _msg(e));
    }
    if (mounted) setState(() => _starting = false);
  }

  Future<void> _install() async {
    try {
      await ref.read(downloadRepositoryProvider).installApk(_kSelfId);
    } catch (e) {
      if (mounted) setState(() => error = '${_msg(e)}\nIf Android asked for permission, allow "Install unknown apps" for DarkStore, then tap Install again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.cfg;
    final repo = ref.watch(downloadRepositoryProvider);
    final t = repo.getTask(_kSelfId);
    final downloading = t != null &&
        (t.status == DownloadStatus.downloading ||
            t.status == DownloadStatus.queued ||
            t.status == DownloadStatus.verifying);
    final done = t != null && t.status == DownloadStatus.completed;
    final failed = t != null && t.status == DownloadStatus.failed;
    final err = error ?? (failed ? (t.errorMessage ?? 'Download failed') : null);
    final busy = downloading || _starting;
    final p = t?.progress ?? 0;
    return PopScope(
      canPop: !cfg.forceUpdate && !busy,
      child: AlertDialog(
        icon: const Icon(Icons.system_update_rounded, size: 36),
        title: Text(cfg.updateTitle.isNotEmpty ? cfg.updateTitle : 'Update available', textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(cfg.updateMessage.isNotEmpty ? cfg.updateMessage : 'A new version (${cfg.latestVersionName}) is available.', textAlign: TextAlign.center),
          if (cfg.notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final n in cfg.notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  ', style: TextStyle(fontSize: 13)),
                            Expanded(child: Text(n, style: const TextStyle(fontSize: 13, height: 1.3))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (busy) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: downloading && p > 0 ? p : null),
            const SizedBox(height: 6),
            Text(downloading && p > 0 ? 'Downloading ${(p * 100).toStringAsFixed(0)}%' : 'Preparing the download…', style: const TextStyle(fontSize: 12)),
          ],
          if (done && !busy) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Downloaded. Tap Install to finish.', style: TextStyle(fontSize: 12))),
          if (err != null && !busy) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err, style: const TextStyle(color: Colors.red, fontSize: 12), textAlign: TextAlign.center)),
        ]),
        actions: [
          if (!cfg.forceUpdate && !busy) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
          FilledButton(
            onPressed: busy ? null : (done ? _install : _go),
            child: Text(busy ? 'Downloading…' : (done ? 'Install' : (err != null ? 'Try again' : 'Update now'))),
          ),
          if (done && err != null && !busy) TextButton(onPressed: _go, child: const Text('Download again')),
        ],
      ),
    );
  }
}
