import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_error.dart';
import '../core/l10n/l10n.dart';
import '../core/services/net_service.dart';
import '../theme/palette.dart';
import 'ui_kit.dart';

/// A full-area "something went wrong" view that speaks plainly.
///
/// `ErrorView.from(error, onRetry: ...)` explains the failure in words a person
/// can act on (no internet / server not answering / session expired ...), offers
/// Retry, tucks the technical text under "Details", and retries by itself once the
/// internet comes back. `ErrorView(message: ...)` still works for a fixed sentence.
class ErrorView extends ConsumerStatefulWidget {
  final String? message;
  final Object? error;
  final VoidCallback? onRetry;

  const ErrorView({super.key, this.message, this.error, this.onRetry});

  const ErrorView.from(Object error, {Key? key, VoidCallback? onRetry})
      : this(key: key, error: error, onRetry: onRetry);

  @override
  ConsumerState<ErrorView> createState() => _ErrorViewState();
}

class _ErrorViewState extends ConsumerState<ErrorView> {
  StreamSubscription<void>? _sub;
  bool _showDetail = false;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    // Internet is back: try again without the person having to tap.
    _sub = Net.reconnected.listen((_) {
      if (!mounted) return;
      final retry = widget.onRetry;
      if (retry != null && _info().retryable) retry();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  AppErrorInfo _info() {
    final e = widget.error;
    if (e != null) return describeError(e);
    return AppErrorInfo(
      Net.isOnline ? ErrorKind.unknown : ErrorKind.offline,
      '',
      widget.message ?? '',
      '',
    );
  }

  static IconData _icon(ErrorKind k) {
    switch (k) {
      case ErrorKind.offline:
        return Icons.wifi_off_rounded;
      case ErrorKind.unreachable:
        return Icons.cloud_off_rounded;
      case ErrorKind.timeout:
        return Icons.hourglass_bottom_rounded;
      case ErrorKind.server:
        return Icons.dns_rounded;
      case ErrorKind.auth:
        return Icons.lock_outline_rounded;
      case ErrorKind.denied:
        return Icons.block_rounded;
      case ErrorKind.notFound:
        return Icons.search_off_rounded;
      case ErrorKind.rateLimited:
        return Icons.speed_rounded;
      case ErrorKind.invalid:
        return Icons.info_outline_rounded;
      case ErrorKind.storage:
        return Icons.sd_storage_rounded;
      case ErrorKind.data:
        return Icons.report_problem_outlined;
      case ErrorKind.cancelled:
      case ErrorKind.unknown:
        return Icons.error_outline_rounded;
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied = true);
    Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(languageProvider); // words follow the chosen language
    final info = _info();
    if (info.isCancel) return const SizedBox.shrink();
    final hasTitle = widget.error != null && info.title.isNotEmpty;
    final retry = widget.onRetry;
    // Network-type problems are neutral (accent); things the person did or cannot do are amber/red.
    final tone = switch (info.kind) {
      ErrorKind.offline || ErrorKind.unreachable || ErrorKind.timeout => Pal.accent,
      ErrorKind.denied || ErrorKind.auth || ErrorKind.invalid => Pal.warning,
      _ => Pal.danger,
    };
    final canRetry = retry != null; // whoever passes onRetry decides; nothing is hidden
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: DsFadeIn(
            // read out as soon as it appears, so a screen-reader user hears that loading failed
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DsIconBadge(_icon(info.kind), tone: tone),
                  const SizedBox(height: Sp.lg),
                  if (hasTitle) ...[
                    Text(info.title, textAlign: TextAlign.center, style: Ty.title),
                    const SizedBox(height: Sp.sm - 2),
                  ],
                  Text(info.message, textAlign: TextAlign.center, style: Ty.body),
                  if (canRetry) ...[
                    const SizedBox(height: Sp.xl),
                    FilledButton.icon(
                      onPressed: retry,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      label: Text(tr('err_retry')),
                    ),
                  ],
                  if (info.detail.isNotEmpty) ...[
                    const SizedBox(height: Sp.sm),
                    TextButton(
                      onPressed: () => setState(() => _showDetail = !_showDetail),
                      style: TextButton.styleFrom(foregroundColor: Pal.sub),
                      child: Text(tr('err_details'), style: Ty.small),
                    ),
                    if (_showDetail) ...[
                      SelectableText(
                        info.detail,
                        textAlign: TextAlign.center,
                        style: Ty.caption,
                      ),
                      TextButton.icon(
                        onPressed: () => _copy(info.detail),
                        icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 16),
                        label: Text(tr(_copied ? 'err_copied' : 'err_copy')),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Nothing here" for a list or screen. Kept as the app-wide name; since v27 it draws the shared
/// [DsEmptyState] (tonal icon, optional title and action). The old `EmptyView(message:, icon:)`
/// calls keep working unchanged.
class EmptyView extends StatelessWidget {
  final String message;
  final IconData icon;
  final String? title;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const EmptyView({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.title,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => DsEmptyState(
        message: message,
        icon: icon,
        title: title,
        actionLabel: actionLabel,
        actionIcon: actionIcon,
        onAction: onAction,
      );
}
