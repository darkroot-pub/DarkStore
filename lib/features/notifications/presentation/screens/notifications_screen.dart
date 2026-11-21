import '../../../../widgets/smart_image.dart';
import '../../../../core/utils/safe_back.dart';
import 'package:flutter/material.dart';
import '../../../../widgets/app_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/push_service.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/notice_model.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/home_skeleton.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../theme/palette.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => NotificationsScreenState();

  Future<List<NoticeModel>> _merged(List<NoticeModel> remote) async {
    final local = await PushService.localNotices();
    final out = <NoticeModel>[...remote];
    final ids = out.map((e) => e.id).toSet();
    for (final m in local) {
      final id = m['id']?.toString() ?? '';
      if (id.isEmpty || ids.contains(id)) continue;
      out.add(NoticeModel(
        id: id,
        title: m['title']?.toString() ?? '',
        message: m['message']?.toString() ?? '',
        imageUrl: m['imageUrl']?.toString() ?? '',
        targetAppId: m['targetAppId']?.toString() ?? '',
        timestamp: (m['timestamp'] is int)
            ? m['timestamp'] as int
            : int.tryParse('${m['timestamp']}') ?? 0,
      ));
    }
    out.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return out;
  }

  Future<void> _openDetail(BuildContext context, WidgetRef ref, NoticeModel n) =>
      showNoticeDialog(context, n);
}

class NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  // FutureBuilder must keep the SAME future across rebuilds, otherwise marking
  // one notice read re-reads disk and flashes the remote-only list each time.
  Future<List<NoticeModel>>? _mergedFuture;
  Object? _remoteKey;

  Future<List<NoticeModel>> _mergedOnce(List<NoticeModel> remote) {
    if (_mergedFuture == null || !identical(_remoteKey, remote)) {
      _remoteKey = remote;
      _mergedFuture = widget._merged(remote);
    }
    return _mergedFuture!;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noticesAsync = ref.watch(noticesProvider);
    final read = ref.watch(readNoticeIdsProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip:
                          MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: () => context.safeBack(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    Expanded(
                      child: Text(
                        ref.tr('notif_title'),
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      tooltip: ref.tr('notif_mark_all'),
                      onPressed: () async {
                        final remote =
                            ref.read(noticesProvider).valueOrNull ?? const [];
                        final all = await widget._merged(remote);
                        await ref
                            .read(readNoticeIdsProvider.notifier)
                            .markRead(all.map((n) => n.id));
                      },
                      icon: const Icon(Icons.done_all_rounded),
                    ),
                    IconButton(tooltip: ref.tr('notif_refresh'),
                      onPressed: () => ref.invalidate(noticesProvider),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: noticesAsync.when(
                  loading: () => const HomeSkeleton(),
                  error: (e, _) => ErrorView.from(
                    e,
                    onRetry: () => ref.invalidate(noticesProvider),
                  ),
                  data: (remote) => FutureBuilder<List<NoticeModel>>(
                    future: _mergedOnce(remote),
                    builder: (context, snap) {
                      final notices = snap.data ?? remote;
                      if (notices.isEmpty) {
                        return EmptyView(
                          message:
                              '${ref.tr('notif_empty')}\n${ref.tr('notif_empty_sub')}',
                          icon: Icons.notifications_none,
                        );
                      }
                      final unread =
                          notices.where((n) => !read.contains(n.id)).length;
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: notices.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          if (i == 0) {
                            return unread == 0
                                ? Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(ref.tr('notif_caught_up'),
                                        style: TextStyle(
                                            color: Pal.mute)),
                                  )
                                : Text('$unread new',
                                    style: TextStyle(
                                        color: Pal.accent,
                                        fontWeight: FontWeight.w700));
                          }
                          final n = notices[i - 1];
                          return _NoticeTile(
                            notice: n,
                            isRead: read.contains(n.id),
                            onTap: () => widget._openDetail(context, ref, n),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  final NoticeModel notice;
  final bool isRead;
  final VoidCallback onTap;
  const _NoticeTile({
    required this.notice,
    required this.isRead,
    required this.onTap,
  });

  Widget _icon() => Container(
        width: 48,
        height: 48,
        color: Pal.tint,
        child: Icon(Icons.notifications_outlined,
            color: Pal.accent),
      );

  @override
  Widget build(BuildContext context) {
    final n = notice;
    return Material(
      color: isRead ? Pal.field : Pal.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: n.imageUrl.startsWith('http')
                    ? SmartImage(n.imageUrl, width: 48, height: 48)
                    : _icon(),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.title.isNotEmpty ? n.title : 'Update',
                      style: TextStyle(
                        fontWeight: isRead ? FontWeight.w500 : FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      n.message,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: Pal.sub),
                    ),
                  ],
                ),
              ),
              if (!isRead)
                Container(
                  width: 9,
                  height: 9,
                  margin: const EdgeInsets.only(top: 4, left: 6),
                  decoration: BoxDecoration(
                    color: Pal.accent,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Detail popup for one notice (also opened when a notification is tapped).
Future<void> showNoticeDialog(BuildContext context, NoticeModel n) async {
  final container = ProviderScope.containerOf(context);
  container.read(readNoticeIdsProvider.notifier).markRead([n.id]);
  final hasTarget = n.targetAppId.isNotEmpty && n.targetAppId != 'all';
  final lang = container.read(languageProvider);
  final go = await showAppDialog<bool>(
    context,
    builder: (ctx) => AppDialog(
      icon: Icons.notifications_active_rounded,
      title: n.title.isNotEmpty ? n.title : 'Update',
      primaryText: hasTarget ? L10n.get('open', lang) : L10n.get('vid_close', lang),
      secondaryText: hasTarget ? L10n.get('vid_close', lang) : null,
      onPrimary: () => Navigator.pop(ctx, hasTarget),
      onSecondary: () => Navigator.pop(ctx, false),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (n.imageUrl.startsWith('http'))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SmartImage(n.imageUrl,
                      fit: BoxFit.cover, width: double.infinity, height: 180, px: 800),
                ),
              ),
            Text(n.message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Pal.sub, height: 1.45)),
            if (n.timestamp > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  DateFormat('d MMM yyyy, HH:mm').format(
                      DateTime.fromMillisecondsSinceEpoch(n.timestamp)),
                  style: TextStyle(fontSize: 11, color: Pal.mute),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (go == true && context.mounted) GoRouter.of(context).push('/app/${n.targetAppId}');
}

