import 'package:flutter/material.dart';
import '../theme/palette.dart';

/// One professional dialog look for the whole app: soft rounded card, round
/// tinted icon, bold title, readable message and full-width pill buttons.
///
/// Use [showConfirmDialog] / [showInfoDialog] for the common cases, or
/// [showAppDialog] with an [AppDialog] for anything custom (forms, lists).
class AppDialog extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? message;

  /// Extra content (text fields, an image, stars …) shown under the message.
  final Widget? content;

  final String primaryText;
  final VoidCallback? onPrimary;

  /// Red primary button for destructive actions (sign out, delete …).
  final bool destructive;
  final String? secondaryText;
  final VoidCallback? onSecondary;

  const AppDialog({
    super.key,
    required this.title,
    this.icon,
    this.iconColor,
    this.message,
    this.content,
    this.primaryText = 'OK',
    this.onPrimary,
    this.destructive = false,
    this.secondaryText,
    this.onSecondary,
  });

  static const danger = Color(0xFFE5484D);

  @override
  Widget build(BuildContext context) {
    final tone = destructive ? danger : (iconColor ?? Pal.accentText);
    // white button text needs a darker fill than the raw accent / red (4.5:1, see Pal.fillFor)
    final fill = destructive ? Pal.darkenFor(danger) : Pal.accentFill;
    return Dialog(
      backgroundColor: Pal.surfaceHi,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: Rd.of(Rd.sheet),
        side: BorderSide(color: Pal.line.withOpacity(Pal.dark ? 0.8 : 0.5)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (icon != null)
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: tone.withOpacity(Pal.dark ? 0.18 : 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: tone, size: 30),
                  ),
                ),
              if (icon != null) const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Pal.ink,
                  height: 1.25,
                  letterSpacing: -0.2,
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: 10),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Pal.sub, height: 1.45),
                ),
              ],
              if (content != null) ...[
                const SizedBox(height: 16),
                content!,
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: onPrimary ?? () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: fill,
                    foregroundColor: Colors.white,
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  child: Text(primaryText),
                ),
              ),
              if (secondaryText != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  height: Hit.min,
                  child: TextButton(
                    onPressed:
                        onSecondary ?? () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      foregroundColor: Pal.sub,
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w600),
                    ),
                    child: Text(secondaryText!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows any dialog with a smooth fade + scale-in.
Future<T?> showAppDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withOpacity(0.5),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, __) => SafeArea(child: Builder(builder: builder)),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Yes/No question. Returns true only when the main button is pressed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  IconData? icon,
  Color? iconColor,
  String confirmText = 'Confirm',
  String cancelText = 'Cancel',
  bool destructive = false,
  Widget? content,
}) async {
  final r = await showAppDialog<bool>(
    context,
    builder: (ctx) => AppDialog(
      icon: icon,
      iconColor: iconColor,
      title: title,
      message: message,
      content: content,
      destructive: destructive,
      primaryText: confirmText,
      secondaryText: cancelText,
      onPrimary: () => Navigator.of(ctx).pop(true),
      onSecondary: () => Navigator.of(ctx).pop(false),
    ),
  );
  return r == true;
}

/// One-button notice.
Future<void> showInfoDialog(
  BuildContext context, {
  required String title,
  String? message,
  IconData icon = Icons.info_rounded,
  Color? iconColor,
  String buttonText = 'Got it',
  Widget? content,
}) {
  return showAppDialog<void>(
    context,
    builder: (ctx) => AppDialog(
      icon: icon,
      iconColor: iconColor,
      title: title,
      message: message,
      content: content,
      primaryText: buttonText,
      onPrimary: () => Navigator.of(ctx).pop(),
    ),
  );
}

/// Theme-level polish so any remaining plain AlertDialog / bottom sheet / snackbar looks like
/// [AppDialog]. Since v27 `AppTheme.build` already sets all of this, so the app no longer needs to
/// call it; it stays for code (and tests) that wrap their own `ThemeData`.
ThemeData withProDialogs(ThemeData t) {
  final cs = t.colorScheme;
  return t.copyWith(
    dialogTheme: DialogTheme(
      backgroundColor: cs.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.sheet)),
      titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: cs.onSurface),
      contentTextStyle: TextStyle(fontSize: 14, height: 1.45, color: cs.onSurfaceVariant),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: cs.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Rd.sheet))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: cs.inverseSurface,
      contentTextStyle: TextStyle(color: cs.onInverseSurface, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.md)),
    ),
  );
}

/// Filled, rounded text field look used inside dialogs.
InputDecoration appFieldDecoration(String label, {String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: Pal.field,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    labelStyle: TextStyle(color: Pal.sub),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Pal.accentText, width: 2)),
  );
}
