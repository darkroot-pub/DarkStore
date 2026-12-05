import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../data/models/app_model.dart';
import '../../../../data/models/submission_model.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/security_status.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/dev_panel_logic.dart';
import 'dev_app_actions.dart';
import 'panel_overview.dart' show submissionVisual;
import 'panel_parts.dart';

/// Submissions: everything sent for review. Rejected ones first (with the reviewer's feedback), then the ones in
/// review (with the live security check), then the finished ones.
class PanelSubmissions extends ConsumerWidget {
  final List<SubmissionModel> subs;
  final List<AppModel> apps;
  final SubFilter filter;
  final ValueChanged<SubFilter> onFilter;
  const PanelSubmissions({super.key, required this.subs, required this.apps, required this.filter, required this.onFilter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (subs.isEmpty) {
      return DsEmptyState(
        icon: Icons.inbox_rounded,
        title: 'Nothing sent yet',
        message: 'When you send an app or an update for review, you can follow every step of the check here.',
        actionLabel: 'Add an app',
        actionIcon: Icons.add_rounded,
        onAction: () => context.push('/submit'),
      );
    }
    int count(SubFilter f) => subs.where((s) => subMatches(s, f)).length;
    final chips = <(SubFilter, String, int)>[
      (SubFilter.all, 'All', subs.length),
      if (count(SubFilter.fix) > 0) (SubFilter.fix, 'Needs fixing', count(SubFilter.fix)),
      if (count(SubFilter.review) > 0) (SubFilter.review, 'In review', count(SubFilter.review)),
      if (count(SubFilter.approved) > 0) (SubFilter.approved, 'Approved', count(SubFilter.approved)),
    ];
    final active = chips.any((c) => c.$1 == filter) ? filter : SubFilter.all;
    final shown = sortSubmissions(subs.where((s) => subMatches(s, active)).toList());
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl + Sp.xxl),
      children: [
        if (chips.length > 1) ...[
          FilterBar<SubFilter>(items: chips, selected: active, onSelected: onFilter),
          const SizedBox(height: Sp.md),
        ],
        for (final s in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.md),
            child: s.isPending
                ? SecurityStatusCard(sub: s, compact: true, onWithdraw: () => removeSubmission(context, ref, s))
                : s.isRejected
                    ? _RejectedCard(sub: s, apps: apps)
                    : _DoneRow(sub: s),
          ),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  final SubmissionModel sub;
  const _Head(this.sub);

  @override
  Widget build(BuildContext context) {
    final (label, tone, icon) = submissionVisual(sub);
    return Row(children: [
      AppIcon(url: sub.logo, size: 44, radius: 11, name: sub.name),
      const SizedBox(width: Sp.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(sub.name.isEmpty ? sub.packageName : sub.name,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.subtitle),
          Text(
              '${sub.isUpdateSubmission ? 'Update' : 'New app'} · v${sub.version}'
              '${shortDate(sub.createdAt).isEmpty ? '' : ' · ${shortDate(sub.createdAt)}'}',
              style: PTy.caption),
        ]),
      ),
      const SizedBox(width: Sp.sm),
      DsPill(label, tone: tone, icon: icon),
    ]);
  }
}

class _RejectedCard extends ConsumerWidget {
  final SubmissionModel sub;
  final List<AppModel> apps;
  const _RejectedCard({required this.sub, required this.apps});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An update is sent again for the app it belongs to (matched by package name); a new app starts a new submission.
    AppModel? owner;
    if (sub.isUpdateSubmission) {
      for (final a in apps) {
        if (a.packageName.isNotEmpty && a.packageName == sub.packageName) owner = a;
      }
    }
    final again = owner != null ? '/submit?update=${owner.id}' : '/submit';
    final feedback = sub.feedback.trim();
    return DsCard(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Head(sub),
        const SizedBox(height: Sp.md),
        PanelNote(
          icon: Icons.rate_review_rounded,
          tone: Pal.danger,
          text: feedback.isEmpty ? 'The reviewer did not add a note. Open the security report for details.' : 'Reviewer: $feedback',
        ),
        const SizedBox(height: Sp.md),
        Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
          FilledButton.icon(
            onPressed: () => context.push(again),
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: const Text('Fix and send again'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, Hit.min)),
          ),
          OutlinedButton.icon(
            onPressed: () => context.push('/security/${sub.id}'),
            icon: const Icon(Icons.shield_outlined, size: 18),
            label: const Text('Security report'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, Hit.min)),
          ),
          TextButton.icon(
            onPressed: () => removeSubmission(context, ref, sub),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('Delete'),
            style: TextButton.styleFrom(foregroundColor: Pal.danger, minimumSize: const Size(0, Hit.min)),
          ),
        ]),
      ]),
    );
  }
}

class _DoneRow extends StatelessWidget {
  final SubmissionModel sub;
  const _DoneRow({required this.sub});

  @override
  Widget build(BuildContext context) {
    return DsCard(
      onTap: () => context.push('/security/${sub.id}'),
      semanticLabel: '${sub.name}, approved. Open the security report.',
      padding: const EdgeInsets.all(Sp.md + 2),
      child: _Head(sub),
    );
  }
}
