import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/services/device_guard_service.dart';
import '../navigation/app_router.dart' show rootNavigatorKey;

/// Wraps the app. When the security check answers "warning" (see the admin panel ->
/// Fraud -> Guard settings), the person gets one clear dialog instead of being
/// blocked straight away.
class GuardWarningHost extends StatefulWidget {
  final Widget child;
  const GuardWarningHost({super.key, required this.child});

  @override
  State<GuardWarningHost> createState() => _GuardWarningHostState();
}

class _GuardWarningHostState extends State<GuardWarningHost> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    DeviceGuardService.warning.addListener(_changed);
  }

  @override
  void dispose() {
    DeviceGuardService.warning.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final w = DeviceGuardService.warning.value;
    if (w == null || _open) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted || _open) return;
      _open = true;
      DeviceGuardService.warning.value = null;
      final left = w['left'] is int ? w['left'] as int : 0;
      final msg = '${w['message'] ?? ''}'.trim();
      await showDialog<void>(
        context: ctx,
        builder: (d) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, size: 36, color: Color(0xFFE0A100)),
          title: Text(tr('guard_warn_t'), textAlign: TextAlign.center),
          content: Text(
            '$msg\n\n${L10n.format(tr('guard_warn_left'), [left])}',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(d), child: Text(tr('guard_warn_ok'))),
          ],
        ),
      );
      _open = false;
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
