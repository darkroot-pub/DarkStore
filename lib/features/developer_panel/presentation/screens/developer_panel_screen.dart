import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/utils/providers.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/dev_panel_logic.dart';
import '../widgets/panel_apps.dart';
import '../widgets/panel_help.dart';
import '../widgets/panel_overview.dart';
import '../widgets/panel_promote.dart';
import '../widgets/panel_submissions.dart';

/// The developer's home: one place for the numbers, the apps, the submissions, promotion and help, in five tabs.
class DeveloperPanelScreen extends ConsumerStatefulWidget {
  /// Which tab to open first (`overview`, `apps`, `submissions`, `promote`, `help`).
  final String? tab;
  const DeveloperPanelScreen({super.key, this.tab});

  @override
  ConsumerState<DeveloperPanelScreen> createState() => _DeveloperPanelScreenState();
}

class _DeveloperPanelScreenState extends ConsumerState<DeveloperPanelScreen> {
  late PanelSection _section;
  AppFilter _appFilter = AppFilter.all;
  SubFilter _subFilter = SubFilter.all;

  @override
  void initState() {
    super.initState();
    _section = PanelSection.values.firstWhere((s) => s.name == widget.tab, orElse: () => PanelSection.overview);
  }

  void _go(PanelSection s, {AppFilter? apps, SubFilter? subs}) {
    setState(() {
      _section = s;
      if (apps != null) _appFilter = apps;
      if (subs != null) _subFilter = subs;
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final profile = user == null ? null : ref.watch(userProfileProvider(user.uid)).valueOrNull;
    final apps = ref.watch(myAppsProvider);
    final allApps = ref.watch(allAppsProvider);
    final subsAsync = ref.watch(mySubmissionsProvider);
    final subs = subsAsync.valueOrNull ?? const <SubmissionModel>[];
    final stats = computeStats(apps, subs);
    final loading = (allApps.isLoading && apps.isEmpty) || (subsAsync.isLoading && subs.isEmpty);

    Widget body;
    if (user == null) {
      body = DsEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Sign in first',
        message: 'The developer panel is for signed-in developers.',
        actionLabel: 'Go to Profile',
        actionIcon: Icons.person_rounded,
        onAction: () => context.go('/profile'),
      );
    } else if (profile != null && !profile.isDeveloper) {
      body = DsEmptyState(
        icon: Icons.verified_outlined,
        title: 'Become a Verified Developer',
        message: 'Publish your own apps and follow them here. You can start from your Profile.',
        actionLabel: 'Open Profile',
        actionIcon: Icons.person_rounded,
        onAction: () => context.go('/profile'),
      );
    } else if (loading) {
      body = const Center(child: DsSpinner(label: 'Loading your apps'));
    } else if (allApps.hasError && apps.isEmpty) {
      body = DsEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load your apps',
        message: 'Please check your internet connection and try again.',
        actionLabel: 'Try again',
        onAction: () => ref.invalidate(allAppsProvider),
      );
    } else {
      body = switch (_section) {
        PanelSection.overview => PanelOverview(
            user: user, profile: profile, stats: stats, apps: apps, subs: subs, onGo: _go),
        PanelSection.apps => PanelApps(
            apps: apps, filter: _appFilter, onFilter: (f) => setState(() => _appFilter = f)),
        PanelSection.submissions => PanelSubmissions(
            subs: subs, apps: apps, filter: _subFilter, onFilter: (f) => setState(() => _subFilter = f)),
        PanelSection.promote => PanelPromote(apps: apps),
        PanelSection.help => const PanelHelp(),
      };
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, Sp.lg, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Developer panel', maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.headline),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => context.push('/submit'),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New app'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2),
                    visualDensity: VisualDensity.compact,
                    textStyle: PTy.label.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ),
            if (user != null && (profile == null || profile.isDeveloper))
              _SectionBar(
                selected: _section,
                onSelected: (s) => _go(s),
                badges: {
                  PanelSection.apps: (stats.suspended, Pal.danger),
                  PanelSection.submissions:
                      stats.rejected > 0 ? (stats.rejected, Pal.danger) : (stats.inReview, Pal.warning),
                },
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: Mo.base,
                switchInCurve: Mo.out,
                child: KeyedSubtree(key: ValueKey('$_section-$loading'), child: body),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SectionBar extends StatelessWidget {
  final PanelSection selected;
  final ValueChanged<PanelSection> onSelected;
  final Map<PanelSection, (int, Color)> badges;
  const _SectionBar({required this.selected, required this.onSelected, required this.badges});

  static const _meta = <PanelSection, (IconData, String)>{
    PanelSection.overview: (Icons.dashboard_rounded, 'Overview'),
    PanelSection.apps: (Icons.apps_rounded, 'My apps'),
    PanelSection.submissions: (Icons.inbox_rounded, 'Submissions'),
    PanelSection.promote: (Icons.campaign_rounded, 'Promote'),
    PanelSection.help: (Icons.help_outline_rounded, 'Help'),
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Sp.gutter, vertical: 5),
        children: [
          for (final s in PanelSection.values)
            Padding(
              padding: const EdgeInsets.only(right: Sp.sm),
              child: _SectionChip(
                icon: _meta[s]!.$1,
                label: _meta[s]!.$2,
                selected: s == selected,
                badge: badges[s] != null && badges[s]!.$1 > 0 ? badges[s] : null,
                onTap: () => onSelected(s),
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final (int, Color)? badge;
  final VoidCallback onTap;
  const _SectionChip({required this.icon, required this.label, required this.selected, required this.badge, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = selected ? Pal.accent : Pal.surface;
    final fg = selected ? Colors.white : Pal.ink;
    return Semantics(
      button: true,
      selected: selected,
      onTap: onTap,
      label: badge == null ? label : '$label, ${badge!.$1} need attention',
      child: ExcludeSemantics(
        child: Material(
          color: bg,
          borderRadius: Rd.chip,
          child: InkWell(
            borderRadius: Rd.chip,
            onTap: onTap,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md),
              decoration: BoxDecoration(
                borderRadius: Rd.chip,
                border: selected ? null : Border.all(color: Pal.line),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: Sp.xs + 1),
                Text(label, style: PTy.label.copyWith(color: fg, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
                if (badge != null) ...[
                  const SizedBox(width: Sp.xs + 1),
                  // a small count: white with the tone's colour on the selected chip, the tone's colour elsewhere
                  Container(
                    constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: selected ? Colors.white : badge!.$2, shape: BoxShape.rectangle, borderRadius: Rd.chip),
                    child: Text('${badge!.$1}',
                        style: PTy.caption.copyWith(
                            color: selected ? badge!.$2 : Colors.white, fontWeight: FontWeight.w900, fontSize: 10.5, height: 1.1)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
