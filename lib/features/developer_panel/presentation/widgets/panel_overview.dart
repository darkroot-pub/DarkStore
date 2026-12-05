import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../data/models/user_model.dart';
import '../../../../features/profile/presentation/widgets/people_list_sheet.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/dev_panel_logic.dart';
import 'panel_parts.dart';

enum PanelSection { overview, apps, submissions, promote, help }

typedef GoTo = void Function(PanelSection section, {AppFilter? apps, SubFilter? subs});

/// Overview: who you are, the numbers, the one thing to do next, quick actions and the latest submissions.
class PanelOverview extends ConsumerWidget {
  final User user;
  final UserModel? profile;
  final DevStats stats;
  final List<AppModel> apps;
  final List<SubmissionModel> subs;
  final GoTo onGo;
  const PanelOverview({
    super.key,
    required this.user,
    required this.profile,
    required this.stats,
    required this.apps,
    required this.subs,
    required this.onGo,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followers = ref.watch(followerIdsProvider(user.uid)).valueOrNull ?? const <String>[];
    final next = nextStep(stats);
    final recent = ([...subs]..sort((a, b) => b.createdAt.compareTo(a.createdAt))).take(3).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl + Sp.xxl),
      children: [
        _Identity(user: user, profile: profile, stats: stats),
        const SizedBox(height: Sp.lg),
        _NextStepCard(next: next, stats: stats, onGo: onGo),
        const SizedBox(height: Sp.lg),
        const PanelHeading('At a glance'),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - Sp.sm) / 2;
          Widget tile(Widget t) => SizedBox(width: w, child: t);
          return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
            tile(StatTile(
              icon: Icons.check_circle_rounded,
              label: 'Live apps',
              value: stats.live,
              note: stats.avgRating > 0 ? 'Average ${stats.avgRating.toStringAsFixed(1)} stars' : null,
              tone: Pal.success,
              onTap: () => onGo(PanelSection.apps, apps: AppFilter.live),
            )),
            tile(StatTile(
              icon: Icons.hourglass_top_rounded,
              label: 'In review',
              value: stats.inReview,
              tone: Pal.warning,
              onTap: () => onGo(PanelSection.submissions, subs: SubFilter.review),
            )),
            tile(StatTile(
              icon: Icons.error_outline_rounded,
              label: 'Needs you',
              value: stats.needsYou,
              note: stats.needsYou == 0 ? 'All good' : null,
              tone: Pal.danger,
              onTap: () => stats.rejected > 0 || stats.suspended == 0
                  ? onGo(PanelSection.submissions, subs: SubFilter.fix)
                  : onGo(PanelSection.apps, apps: AppFilter.attention),
            )),
            tile(StatTile(
              icon: Icons.groups_rounded,
              label: 'Followers',
              value: followers.length,
              tone: Pal.info,
              onTap: () => showPeopleListSheet(context, title: 'Followers', uids: followers),
            )),
          ]);
        }),
        const SizedBox(height: Sp.xl),
        const PanelHeading('Quick actions'),
        _QuickActions(apps: apps),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: Sp.xl),
          PanelHeading('Latest submissions',
              trailing: TextButton(
                  onPressed: () => onGo(PanelSection.submissions, subs: SubFilter.all), child: const Text('See all'))),
          DsCard(
            padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.xs),
            child: Column(children: [
              for (var i = 0; i < recent.length; i++) ...[
                if (i > 0) Divider(height: 1, color: Pal.line),
                _RecentRow(sub: recent[i]),
              ],
            ]),
          ),
        ],
      ],
    );
  }
}

class _Identity extends StatelessWidget {
  final User user;
  final UserModel? profile;
  final DevStats stats;
  const _Identity({required this.user, required this.profile, required this.stats});

  @override
  Widget build(BuildContext context) {
    final name = (profile?.developerName.isNotEmpty ?? false)
        ? profile!.developerName
        : (profile?.displayName.isNotEmpty ?? false)
            ? profile!.displayName
            : (user.displayName ?? 'Developer');
    final photo = (profile?.profilePhotoUrl.isNotEmpty ?? false) ? profile!.profilePhotoUrl : (user.photoURL ?? '');
    return DsCard(
      onTap: () => context.push('/developer/${user.uid}'),
      semanticLabel: 'Your public developer page: $name',
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: photo.startsWith('http')
              ? SmartImage(photo, name: name, width: 56, height: 56)
              : Container(
                  width: 56,
                  height: 56,
                  color: Pal.tint,
                  child: Icon(Icons.person_rounded, size: 28, color: Pal.accent),
                ),
        ),
        const SizedBox(width: Sp.md + 2),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.title),
            const SizedBox(height: 3),
            Wrap(spacing: Sp.xs + 2, runSpacing: Sp.xs, children: [
              DsPill('Verified developer', tone: Pal.success, icon: Icons.verified_rounded),
              DsPill('${stats.apps} ${stats.apps == 1 ? 'app' : 'apps'}', tone: Pal.accent),
            ]),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: Pal.mute),
      ]),
    );
  }
}

class _NextStepCard extends StatelessWidget {
  final DevNext next;
  final DevStats stats;
  final GoTo onGo;
  const _NextStepCard({required this.next, required this.stats, required this.onGo});

  @override
  Widget build(BuildContext context) {
    late final IconData icon;
    late final Color tone;
    late final String title, body, button;
    late final VoidCallback go;
    switch (next) {
      case DevNext.addFirstApp:
        icon = Icons.rocket_launch_rounded;
        tone = Pal.accent;
        title = 'Publish your first app';
        body = 'Add your APK link and the app details. DarkStore scans it automatically before it goes live.';
        button = 'Add an app';
        go = () => context.push('/submit');
      case DevNext.suspended:
        icon = Icons.block_rounded;
        tone = Pal.danger;
        title = stats.suspended == 1 ? 'One of your apps is suspended' : '${stats.suspended} of your apps are suspended';
        body = 'Open the app to read the reason. You can edit its details and send a new build.';
        button = 'See my apps';
        go = () => onGo(PanelSection.apps, apps: AppFilter.attention);
      case DevNext.fixRejected:
        icon = Icons.build_circle_rounded;
        tone = Pal.danger;
        title = stats.rejected == 1 ? 'One submission needs fixing' : '${stats.rejected} submissions need fixing';
        body = 'Read the reviewer feedback, fix what it says, then send it again.';
        button = 'Open submissions';
        go = () => onGo(PanelSection.submissions, subs: SubFilter.fix);
      case DevNext.waitingReview:
        icon = Icons.hourglass_top_rounded;
        tone = Pal.warning;
        title = stats.inReview == 1 ? 'One submission is in review' : '${stats.inReview} submissions are in review';
        body = 'Nothing to do right now. The result shows up here as soon as it is ready.';
        button = 'Track progress';
        go = () => onGo(PanelSection.submissions, subs: SubFilter.review);
      case DevNext.resumeHeld:
        icon = Icons.pause_circle_rounded;
        tone = const Color(0xFF64748B);
        title = 'Your apps are on hold';
        body = 'They are hidden from the store. Publish one again whenever you are ready.';
        button = 'Open my apps';
        go = () => onGo(PanelSection.apps, apps: AppFilter.onHold);
      case DevNext.promote:
        icon = Icons.campaign_rounded;
        tone = Pal.gold;
        title = 'Get more people to see your app';
        body = 'Win the top banner on Home and make your store page stronger.';
        button = 'Open Promote';
        go = () => onGo(PanelSection.promote);
    }
    final fg = Pal.accentTextFor(tone, dark: Pal.dark, amoled: Pal.amoled);
    return Container(
      padding: const EdgeInsets.all(Sp.lg),
      decoration: BoxDecoration(
        borderRadius: Rd.card,
        color: tone.withOpacity(Pal.dark ? .16 : .09),
        border: Border.all(color: tone.withOpacity(.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          DsIconBadge(icon, size: 44, tone: tone),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NEXT STEP', style: PTy.caption.copyWith(color: fg, letterSpacing: .8, fontWeight: FontWeight.w800)),
              Semantics(header: true, child: Text(title, style: PTy.subtitle)),
            ]),
          ),
        ]),
        const SizedBox(height: Sp.sm + 2),
        Text(body, style: PTy.body),
        const SizedBox(height: Sp.md),
        FilledButton(
          onPressed: go,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
          child: Text(button),
        ),
      ]),
    );
  }
}

class _QuickActions extends StatelessWidget {
  final List<AppModel> apps;
  const _QuickActions({required this.apps});

  Future<void> _forApp(BuildContext context, String title, String Function(AppModel) route) async {
    final a = await pickApp(context, apps, title: title);
    if (a != null && context.mounted) context.push(route(a));
  }

  @override
  Widget build(BuildContext context) {
    final hasApps = apps.isNotEmpty;
    final items = <(IconData, String, VoidCallback)>[
      (Icons.add_circle_rounded, 'New app', () => context.push('/submit')),
      if (hasApps)
        (Icons.system_update_alt_rounded, 'Send a new build',
            () => _forApp(context, 'Send a new build for…', (a) => '/submit?update=${a.id}')),
      if (hasApps)
        (Icons.edit_rounded, 'Edit app details',
            () => _forApp(context, 'Edit details of…', (a) => '/submit?update=${a.id}&mode=edit')),
      (Icons.menu_book_rounded, 'Publishing guide', () => context.push('/publish-guide')),
    ];
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - Sp.sm) / 2;
      return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        for (final (icon, label, onTap) in items)
          SizedBox(
            width: w,
            child: DsCard(
              onTap: onTap,
              padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2, vertical: Sp.md),
              child: Row(children: [
                Icon(icon, size: 22, color: Pal.accentText),
                const SizedBox(width: Sp.sm + 2),
                Expanded(child: Text(label, style: PTy.label)),
              ]),
            ),
          ),
      ]);
    });
  }
}

class _RecentRow extends StatelessWidget {
  final SubmissionModel sub;
  const _RecentRow({required this.sub});

  @override
  Widget build(BuildContext context) {
    final (label, tone, icon) = submissionVisual(sub);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.md),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sub.name.isEmpty ? sub.packageName : sub.name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.subtitle),
            Text('${sub.isUpdateSubmission ? 'Update' : 'New app'} · v${sub.version}'
                '${shortDate(sub.createdAt).isEmpty ? '' : ' · ${shortDate(sub.createdAt)}'}',
                style: PTy.caption),
          ]),
        ),
        const SizedBox(width: Sp.sm),
        DsPill(label, tone: tone, icon: icon),
      ]),
    );
  }
}

/// Label, colour and icon of a submission's status.
(String, Color, IconData) submissionVisual(SubmissionModel s) {
  if (s.isRejected) return ('Needs fixing', Pal.danger, Icons.error_outline_rounded);
  if (s.isApproved) return ('Approved', Pal.success, Icons.check_circle_rounded);
  return ('In review', Pal.warning, Icons.hourglass_top_rounded);
}
