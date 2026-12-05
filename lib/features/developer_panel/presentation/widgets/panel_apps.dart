import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/dev_panel_logic.dart';
import 'dev_app_actions.dart';
import 'panel_parts.dart';

/// My apps: one card per app with its state and the things you can do to it.
class PanelApps extends ConsumerWidget {
  final List<AppModel> apps;
  final AppFilter filter;
  final ValueChanged<AppFilter> onFilter;
  const PanelApps({super.key, required this.apps, required this.filter, required this.onFilter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (apps.isEmpty) {
      return DsEmptyState(
        icon: Icons.apps_rounded,
        title: 'No apps yet',
        message: 'Apps you publish show up here, with their state and quick actions.',
        actionLabel: 'Add your first app',
        actionIcon: Icons.add_rounded,
        onAction: () => context.push('/submit'),
      );
    }
    int count(AppFilter f) => apps.where((a) => appMatches(a, f)).length;
    final chips = <(AppFilter, String, int)>[
      (AppFilter.all, 'All', apps.length),
      if (count(AppFilter.live) > 0) (AppFilter.live, 'Live', count(AppFilter.live)),
      if (count(AppFilter.onHold) > 0) (AppFilter.onHold, 'On hold', count(AppFilter.onHold)),
      if (count(AppFilter.attention) > 0) (AppFilter.attention, 'Needs attention', count(AppFilter.attention)),
    ];
    // a filter whose apps are gone (e.g. the last held app was published again) falls back to "All"
    final active = chips.any((c) => c.$1 == filter) ? filter : AppFilter.all;
    final shown = apps.where((a) => appMatches(a, active)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl + Sp.xxl),
      children: [
        if (chips.length > 1) ...[
          FilterBar<AppFilter>(items: chips, selected: active, onSelected: onFilter),
          const SizedBox(height: Sp.md),
        ],
        for (final a in shown)
          Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: _AppCard(app: a)),
        DsCard(
          onTap: () => context.push('/submit'),
          child: Row(children: [
            DsIconBadge(Icons.add_rounded, size: 40, tone: Pal.accent),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Add a new app', style: PTy.subtitle),
                Text('It is scanned automatically before it goes live.', style: PTy.small),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: Pal.mute),
          ]),
        ),
      ],
    );
  }
}

class _AppCard extends ConsumerWidget {
  final AppModel app;
  const _AppCard({required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = devAppState(app);
    final v = appStateVisual(state);
    final meta = <String>[
      'v${app.version}',
      if (app.category.isNotEmpty) app.category,
      if (app.sizeLabel.isNotEmpty) app.sizeLabel,
    ];
    return DsCard(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: Rd.field,
          onTap: () => context.push('/app/${app.id}'),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AppIcon(url: app.logo, size: 48, radius: 12, name: app.name),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.title),
                const SizedBox(height: 2),
                Text(meta.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.small),
                const SizedBox(height: Sp.sm),
                Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs, children: [
                  DsPill(v.label, tone: v.tone, icon: v.icon),
                  if (app.rating > 0)
                    DsPill(app.rating.toStringAsFixed(1), tone: Pal.gold, icon: Icons.star_rounded),
                  if (app.hasAds) DsPill('Contains ads', tone: Pal.info),
                ]),
              ]),
            ),
          ]),
        ),
        if (state == DevAppState.onHold) ...[
          const SizedBox(height: Sp.md),
          PanelNote(
            icon: Icons.visibility_off_rounded,
            tone: const Color(0xFF64748B),
            text: app.holdReason.isNotEmpty
                ? 'Hidden from the store: ${app.holdReason}'
                : 'Hidden from the store. Your data is kept. Tap "Publish again" any time.',
          ),
        ],
        if (state == DevAppState.suspended) ...[
          const SizedBox(height: Sp.md),
          PanelNote(
            icon: Icons.block_rounded,
            tone: Pal.danger,
            text: app.suspensionReason.isNotEmpty
                ? 'Suspended: ${app.suspensionReason}'
                : 'This app is suspended. Edit its details or send a new build, then contact support.',
          ),
        ],
        if (state == DevAppState.upcoming && app.expectedRelease.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          PanelNote(
            icon: Icons.schedule_rounded,
            tone: const Color(0xFF9C27B0),
            text: 'Shown as "coming soon". Expected: ${app.expectedRelease}.',
          ),
        ],
        const SizedBox(height: Sp.sm),
        Divider(height: 1, color: Pal.line),
        const SizedBox(height: Sp.xs),
        Row(children: [
          Expanded(child: _Act(Icons.open_in_new_rounded, 'View', () => context.push('/app/${app.id}'))),
          Expanded(child: _Act(Icons.edit_rounded, 'Edit', () => context.push('/submit?update=${app.id}&mode=edit'))),
          Expanded(child: _Act(Icons.system_update_alt_rounded, 'New build', () => context.push('/submit?update=${app.id}'))),
          if (state == DevAppState.live || state == DevAppState.upcoming || state == DevAppState.onHold)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_horiz_rounded, color: Pal.sub),
              color: Pal.surface,
              onSelected: (v) => v == 'hold' ? holdApp(context, ref, app) : resumeApp(context, ref, app),
              itemBuilder: (_) => [
                if (state == DevAppState.onHold)
                  PopupMenuItem(
                      value: 'resume',
                      child: Row(children: [
                        Icon(Icons.play_circle_outline_rounded, size: 20, color: Pal.accentText),
                        const SizedBox(width: Sp.sm + 2),
                        Text('Publish again', style: PTy.label),
                      ]))
                else
                  PopupMenuItem(
                      value: 'hold',
                      child: Row(children: [
                        Icon(Icons.pause_circle_outline_rounded, size: 20, color: Pal.sub),
                        const SizedBox(width: Sp.sm + 2),
                        Text('Put on hold', style: PTy.label),
                      ])),
              ],
            ),
        ]),
      ]),
    );
  }
}

class _Act extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Act(this.icon, this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(
        minimumSize: const Size(0, Hit.min),
        padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
        textStyle: PTy.label,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
