import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/repositories/download_repository.dart';
import '../../../../theme/app_theme.dart';
import '../../../../widgets/error_view.dart';
import '../../../../theme/palette.dart';
import '../../../../core/errors/app_error.dart';

class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(downloadRepositoryProvider).restoreCompleted();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild periodically while any download is active
    final repo = ref.watch(downloadRepositoryProvider);
    final tasks = repo.tasks.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return Scaffold(
      appBar: AppBar(title: const Text('Downloads')),
      body: tasks.isEmpty
          ? const EmptyView(
              message: 'No downloads yet.\nDownload an app from its details page.',
              icon: Icons.download_outlined,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: tasks.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final t = tasks[i];
                return _DownloadTile(
                  task: t,
                  onCancel: () async {
                    await repo.cancelDownload(t.appId);
                    if (!mounted) return;
                    setState(() {});
                  },
                  onInstall: () async {
                    try {
                      await repo.installApk(t.appId);
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(friendly(e))),
                        );
                      }
                    }
                  },
                  onDelete: () async {
                    await repo.deleteDownload(t.appId);
                    if (!mounted) return;
                    setState(() {});
                  },
                );
              },
            ),
    );
  }
}

class _DownloadTile extends StatelessWidget {
  final DownloadTask task;
  final VoidCallback onCancel;
  final VoidCallback onInstall;
  final VoidCallback onDelete;

  const _DownloadTile({
    required this.task,
    required this.onCancel,
    required this.onInstall,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.appName,
                  style: TextStyle(
                    color: Pal.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
              _statusBadge(task.status),
            ],
          ),
          if (task.status == DownloadStatus.downloading) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: task.progress > 0 ? task.progress : null,
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
            ),
            const SizedBox(height: 4),
            Text(
              '${(task.progress * 100).toStringAsFixed(0)}%'
              '${task.totalBytes > 0 ? ' • ${_formatBytes(task.receivedBytes)} / ${_formatBytes(task.totalBytes)}' : ''}',
              style: TextStyle(
                color: Pal.mute,
                fontSize: 12,
              ),
            ),
          ],
          if (task.errorMessage != null &&
              task.status == DownloadStatus.failed) ...[
            const SizedBox(height: 6),
            Text(
              task.errorMessage!,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (task.status == DownloadStatus.downloading)
                TextButton(onPressed: onCancel, child: const Text('Cancel')),
              if (task.status == DownloadStatus.completed) ...[
                ElevatedButton(
                  onPressed: onInstall,
                  child: const Text('Install'),
                ),
                const SizedBox(width: 8),
              ],
              const Spacer(),
              IconButton(tooltip: 'Delete', 
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 20),
                color: Pal.mute,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusBadge(DownloadStatus status) {
    Color color;
    String label;
    switch (status) {
      case DownloadStatus.downloading:
        color = Pal.accent;
        label = 'Downloading';
        break;
      case DownloadStatus.completed:
        color = AppColors.success;
        label = 'Ready';
        break;
      case DownloadStatus.failed:
        color = AppColors.error;
        label = 'Failed';
        break;
      case DownloadStatus.cancelled:
        color = Pal.mute;
        label = 'Cancelled';
        break;
      default:
        color = Pal.mute;
        label = status.name;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
