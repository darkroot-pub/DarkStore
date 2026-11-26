import 'package:flutter/material.dart';

import '../theme/palette.dart';

/// Small building blocks shared by the v27 screens. They only use the tokens in `palette.dart`
/// (`Sp`, `Rd`, `El`, `Ty`, `Hit`, `Mo`), so a screen that uses them is automatically consistent
/// in light, dark and OLED, and every tap target is at least 48dp.

/// A round tonal badge around an icon (empty states, dialogs, feature rows).
///
/// The icon colour is the tone adjusted for contrast on the badge, so a pale tone never ends up as
/// a faint icon on a pale disc.
class DsIconBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color? tone;

  const DsIconBadge(this.icon, {super.key, this.size = 72, this.tone});

  @override
  Widget build(BuildContext context) {
    final t = tone ?? Pal.accent;
    final fg = Pal.accentTextFor(t, dark: Pal.dark, amoled: Pal.amoled);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: t.withOpacity(Pal.dark ? .16 : .12),
        ),
        child: Icon(icon, size: size * .46, color: fg),
      ),
    );
  }
}

/// Soft entrance (fade + 8dp rise) for state views. Does nothing when the system asks for
/// reduced motion, and animates only opacity and a translate, so it is cheap.
class DsFadeIn extends StatelessWidget {
  final Widget child;
  const DsFadeIn({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Mo.slow,
      curve: Mo.out,
      child: child,
      builder: (context, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: c),
      ),
    );
  }
}

/// The one empty / "nothing matches" / "nothing yet" view.
///
/// A tonal icon, an optional title, one calm sentence and an optional action. [EmptyView] in
/// `error_view.dart` is a thin wrapper around it, so every existing empty list gets this look.
class DsEmptyState extends StatelessWidget {
  final IconData icon;
  final String? title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final Color? tone;

  const DsEmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.title,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final hasAction = actionLabel != null && onAction != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Sp.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: DsFadeIn(
            child: Semantics(
              container: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DsIconBadge(icon, tone: tone),
                  const SizedBox(height: Sp.lg),
                  if (title != null) ...[
                    Text(title!, textAlign: TextAlign.center, style: Ty.title),
                    const SizedBox(height: Sp.sm - 2),
                  ],
                  Text(message, textAlign: TextAlign.center, style: Ty.body),
                  if (hasAction) ...[
                    const SizedBox(height: Sp.xl),
                    FilledButton(
                      onPressed: onAction,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(Hit.min * 2, Hit.min),
                        backgroundColor: Pal.tint,
                        foregroundColor: Pal.accentText,
                        shape: RoundedRectangleBorder(borderRadius: Rd.field),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(actionIcon ?? Icons.refresh_rounded, size: 20),
                          const SizedBox(width: Sp.sm),
                          Text(actionLabel!),
                        ],
                      ),
                    ),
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

/// A small tonal label ("Verified", "Premium", "New"): icon + text on a tinted pill. The text
/// colour is adjusted until it has 4.5:1 contrast on the surface, whatever the tone.
class DsPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color tone;

  const DsPill(this.label, {super.key, required this.tone, this.icon});

  @override
  Widget build(BuildContext context) {
    final fg = Pal.accentTextFor(tone, dark: Pal.dark, amoled: Pal.amoled);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.sm + 1, vertical: Sp.xs - 0.5),
      decoration: BoxDecoration(
        color: tone.withOpacity(Pal.dark ? .18 : .12),
        borderRadius: Rd.chip,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: Sp.xs - 1),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ty.caption.copyWith(color: fg, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// A calm tappable card: surface colour, hairline in dark mode / soft shadow in light mode, the
/// ink ripple clipped to the corners, and a minimum height of 48dp.
class DsCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  /// Read aloud by screen readers instead of the child's own text when set.
  final String? semanticLabel;

  const DsCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.all(Sp.lg),
    this.radius = Rd.lg,
    this.color,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final r = Rd.of(radius);
    final tappable = onTap != null || onLongPress != null;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Pal.surface,
        borderRadius: r,
        border: El.border,
        boxShadow: El.card,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: r,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Hit.min),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
    if (!tappable) return card;
    return Semantics(
      button: true,
      container: true,
      label: semanticLabel,
      child: card,
    );
  }
}

/// Screen-reader friendly loading indicator with the accent colour and a fixed size.
class DsSpinner extends StatelessWidget {
  final double size;
  final String? label;
  const DsSpinner({super.key, this.size = 28, this.label});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      liveRegion: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CircularProgressIndicator(strokeWidth: size < 24 ? 2.2 : 3, color: Pal.accentText),
      ),
    );
  }
}
