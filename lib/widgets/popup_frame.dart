import 'package:flutter/material.dart';

/// Shows a screen-like widget as a centred POPUP (rounded card on a dimmed screen)
/// instead of a dedicated full page. Back and the outside tap behave like any dialog.
Future<T?> showPopupPage<T>(BuildContext context, Widget page, {bool dismissible = false}) {
  final h = MediaQuery.of(context).size.height;
  return showDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: dismissible,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(constraints: BoxConstraints(maxHeight: h * 0.88, maxWidth: 520), child: page),
    ),
  );
}
