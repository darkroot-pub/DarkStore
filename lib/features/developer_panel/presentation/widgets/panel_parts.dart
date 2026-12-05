import 'package:flutter/material.dart';

import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/dev_panel_logic.dart';

/// Label, colour and icon of an app state. Colour is never the only signal: every state also has words and an icon.
class StateVisual {
  final String label;
  final Color tone;
  final IconData icon;
  const StateVisual(this.label, this.tone, this.icon);
}

StateVisual appStateVisual(DevAppState s) {
  switch (s) {
    case DevAppState.live:
      return StateVisual('Live', Pal.success, Icons.check_circle_rounded);
    case DevAppState.upcoming:
      return const StateVisual('Upcoming', Color(0xFF9C27B0), Icons.schedule_rounded);
    case DevAppState.onHold:
      return const StateVisual('On hold', Color(0xFF64748B), Icons.pause_circle_rounded);
    case DevAppState.suspended:
      return StateVisual('Suspended', Pal.danger, Icons.block_rounded);
    case DevAppState.pending:
      return StateVisual('Pending', Pal.warning, Icons.hourglass_top_rounded);
  }
}

/// A section title with an optional line under it and an optional action on the right.
class PanelHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const PanelHeading(this.title, {super.key, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm + 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: PTy.title)),
            if (subtitle != null) Text(subtitle!, style: PTy.small),
          ]),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// A calm tinted line with an icon: a reason, a hint, a warning.
class PanelNote extends StatelessWidget {
  final IconData icon;
  final Color tone;
  final String text;
  const PanelNote({super.key, required this.icon, required this.tone, required this.text});

  @override
  Widget build(BuildContext context) {
    final fg = Pal.accentTextFor(tone, dark: Pal.dark, amoled: Pal.amoled);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Sp.md),
      decoration: BoxDecoration(color: tone.withOpacity(Pal.dark ? .16 : .10), borderRadius: Rd.field),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: Sp.sm + 2),
        Expanded(child: Text(text, style: PTy.small.copyWith(color: Pal.ink))),
      ]),
    );
  }
}

/// A number with a label, tappable. The number counts up once when it first appears.
class StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final int? value;
  final String? text; // shown instead of [value] (for "4.5")
  final String? note;
  final Color tone;
  final VoidCallback? onTap;
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.text,
    this.note,
    required this.tone,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = Pal.accentTextFor(tone, dark: Pal.dark, amoled: Pal.amoled);
    final shown = text ?? '${value ?? 0}';
    return DsCard(
      onTap: onTap,
      semanticLabel: '$label: $shown${note == null ? '' : ', $note'}',
      padding: const EdgeInsets.all(Sp.md + 2),
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: tone.withOpacity(Pal.dark ? .2 : .13), shape: BoxShape.circle),
              child: Icon(icon, size: 17, color: fg),
            ),
            const Spacer(),
            if (onTap != null) Icon(Icons.chevron_right_rounded, size: 18, color: Pal.mute),
          ]),
          const SizedBox(height: Sp.sm),
          if (text != null)
            Text(shown, style: PTy.headline.copyWith(color: fg))
          else
            TweenAnimationBuilder<double>(
              tween: Tween(end: (value ?? 0).toDouble()),
              duration: Mo.slow * 2,
              curve: Mo.out,
              builder: (context, v, _) => Text('${v.round()}', style: PTy.headline.copyWith(color: fg)),
            ),
          Text(label, style: PTy.small),
          if (note != null) Text(note!, style: PTy.caption),
        ]),
      ),
    );
  }
}

/// A row of filter chips with a count on each. Only chips that make sense are passed in.
class FilterBar<T> extends StatelessWidget {
  final List<(T, String, int)> items;
  final T selected;
  final ValueChanged<T> onSelected;
  const FilterBar({super.key, required this.items, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: Sp.sm, runSpacing: Sp.xs + 2, children: [
      for (final (value, label, count) in items)
        ChoiceChip(
          label: Text('$label  $count'),
          labelStyle: PTy.label.copyWith(color: selected == value ? Pal.onAccent : Pal.ink),
          selected: selected == value,
          showCheckmark: false,
          selectedColor: Pal.accentFill,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
          onSelected: (_) => onSelected(value),
        ),
    ]);
  }
}

/// An app's icon with its name, as one line (used in pickers and lists).
class AppLine extends StatelessWidget {
  final AppModel app;
  final Widget? trailing;
  const AppLine(this.app, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      AppIcon(url: app.logo, size: 40, radius: 10, name: app.name),
      const SizedBox(width: Sp.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.subtitle),
          Text('v${app.version}', style: PTy.caption),
        ]),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

/// Which app? Returns the only one straight away, otherwise asks in a bottom sheet.
Future<AppModel?> pickApp(BuildContext context, List<AppModel> apps, {required String title}) async {
  if (apps.isEmpty) return null;
  if (apps.length == 1) return apps.first;
  return showModalBottomSheet<AppModel>(
    context: context,
    showDragHandle: true,
    backgroundColor: Pal.surface,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.lg),
          children: [
            Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: Text(title, style: PTy.title)),
            for (final a in apps)
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.sm),
                child: DsCard(
                  onTap: () => Navigator.of(ctx).pop(a),
                  padding: const EdgeInsets.all(Sp.md),
                  child: AppLine(a, trailing: Icon(Icons.chevron_right_rounded, color: Pal.mute)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
