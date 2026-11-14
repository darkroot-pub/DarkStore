import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_error.dart';
import '../core/l10n/l10n.dart';
import '../core/services/net_service.dart';
import '../theme/palette.dart';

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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icon(info.kind), size: 56, color: Pal.mute),
              const SizedBox(height: 16),
              if (hasTitle) ...[
                Text(
                  info.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Pal.ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Text(
                info.message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Pal.sub, fontSize: 15, height: 1.35),
              ),
              if (retry != null && info.kind != ErrorKind.denied && info.kind != ErrorKind.notFound) ...[
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: retry,
                  icon: const Icon(Icons.refresh),
                  label: Text(tr('err_retry')),
                ),
              ],
              if (info.detail.isNotEmpty) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() => _showDetail = !_showDetail),
                  child: Text(tr('err_details'), style: TextStyle(color: Pal.mute, fontSize: 12.5)),
                ),
                if (_showDetail) ...[
                  SelectableText(
                    info.detail,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Pal.mute, fontSize: 11.5),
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
    );
  }
}

class EmptyView extends StatelessWidget {
  final String message;
  final IconData icon;
  const EmptyView({super.key, required this.message, this.icon = Icons.inbox_outlined});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Pal.mute),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Pal.sub, fontSize: 15)),
          ],
        ),
      ),
    );
  }
}
