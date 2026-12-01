import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/skeleton.dart';
import '../../data/auction_logic.dart';

export '../../data/auction_logic.dart' show leftText;

/// Building blocks shared by the auction cards. Colours, spacing and type come from the app's design tokens
/// (`Pal`, `Sp`, `Rd`, `Ty`, `El`), so the page follows Light / Dark / OLED and the chosen accent by itself.

/// A card on the auction page. A [tone] puts a coloured edge on it (winning, needs attention...).
class AuctionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? tone;
  const AuctionCard({super.key, required this.child, this.padding = const EdgeInsets.all(Sp.lg), this.tone});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: Rd.card,
        border: tone == null ? El.border : Border.all(color: tone!.withOpacity(.6), width: 1.2),
        boxShadow: El.card,
      ),
      child: Padding(
        padding: padding,
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// Section heading inside a card: small icon, title, optional widget on the right.
class CardTitle extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? trailing;
  const CardTitle(this.icon, this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 20, color: Pal.accentText),
      const SizedBox(width: Sp.sm),
      Expanded(child: Text(text, style: Ty.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis)),
      if (trailing != null) trailing!,
    ]);
  }
}

/// A short tinted message with an icon: results ("+10 points added"), warnings, hints.
/// [live] makes a screen reader announce it when it appears.
class InfoNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? tone;
  final bool live;
  const InfoNote({super.key, required this.icon, required this.text, this.tone, this.live = false});

  @override
  Widget build(BuildContext context) {
    final t = tone ?? Pal.info;
    final fg = Pal.accentTextFor(t, dark: Pal.dark, amoled: Pal.amoled);
    return Semantics(
      liveRegion: live,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Sp.md),
        decoration: BoxDecoration(
          color: t.withOpacity(Pal.dark ? .16 : .10),
          borderRadius: Rd.field,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Icon(icon, size: 20, color: fg)),
          const SizedBox(width: Sp.sm + 2),
          Expanded(child: Text(text, style: Ty.small.copyWith(color: Pal.ink, height: 1.4))),
        ]),
      ),
    );
  }
}

/// One number with a caption ("Your points / 70").
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? note;
  final Color? tone;
  const StatTile({super.key, required this.icon, required this.label, required this.value, this.note, this.tone});

  @override
  Widget build(BuildContext context) {
    final fg = Pal.accentTextFor(tone ?? Pal.accent, dark: Pal.dark, amoled: Pal.amoled);
    return Semantics(
      container: true,
      label: '$label: $value${note == null ? '' : ', $note'}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm + 2),
          decoration: BoxDecoration(color: Pal.field, borderRadius: Rd.field),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: Sp.xs),
              Expanded(child: Text(label, style: Ty.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 2),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Ty.title.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            if (note != null) Text(note!, style: Ty.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ),
    );
  }
}

/// Counts down to [endsAt] and calls [onEnded] once when it reaches zero (so the page can load the result).
class Countdown extends StatefulWidget {
  final DateTime endsAt;
  final TextStyle? style;
  final VoidCallback? onEnded;
  const Countdown({super.key, required this.endsAt, this.style, this.onEnded});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!_fired && widget.endsAt.difference(DateTime.now()).inSeconds <= 0) {
        _fired = true;
        widget.onEnded?.call();
      }
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant Countdown old) {
    super.didUpdateWidget(old);
    if (old.endsAt != widget.endsAt) _fired = false; // a new round: arm again
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.endsAt.difference(DateTime.now()).inSeconds;
    final text = leftText(left);
    return Semantics(
      label: 'Time left: $text',
      child: ExcludeSemantics(
        child: Text(
          text,
          maxLines: 1,
          style: (widget.style ?? Ty.display).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}

/// Placeholder shown while the page loads: the same shapes as the real cards, so nothing jumps.
class AuctionSkeleton extends StatelessWidget {
  const AuctionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonScope(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl),
        children: const [
          Skeleton(height: 210, radius: Rd.lg),
          SizedBox(height: Sp.md),
          Skeleton(height: 170, radius: Rd.lg),
          SizedBox(height: Sp.md),
          Skeleton(height: 250, radius: Rd.lg),
        ],
      ),
    );
  }
}
