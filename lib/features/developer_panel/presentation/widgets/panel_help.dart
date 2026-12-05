import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/ui_kit.dart';
import 'panel_parts.dart';

/// Help: the publishing guide, how review works in plain words, and support.
class PanelHelp extends StatelessWidget {
  const PanelHelp({super.key});

  static const _faq = <(IconData, String, String)>[
    (
      Icons.shield_moon_rounded,
      'How is my app checked?',
      'Every APK is checked for its signature, package details and permissions, and scanned for malware. '
          'Some apps need a person to look at them before they can go live. You can follow each step in Submissions.'
    ),
    (
      Icons.system_update_alt_rounded,
      'How do I send an update?',
      'Use "New build" on the app. The new version code must be higher than the published one. '
          'You can send another update after the last one is published or rejected, or withdraw it to change it.'
    ),
    (
      Icons.edit_rounded,
      'Do changes to my store page need a review?',
      'Changes to the name, description, screenshots and other details go live at once. '
          'Only a changed APK link starts a new review.'
    ),
    (
      Icons.pause_circle_outline_rounded,
      'What does "Put on hold" do?',
      'It hides the app from the store and stops downloads. Nothing is deleted: your data, ratings and reviews stay saved, '
          'and you can publish it again whenever you want.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl + Sp.xxl),
      children: [
        _Link(Icons.menu_book_rounded, 'Publishing guide', 'Step by step: from your APK to a live app.', () => context.push('/publish-guide')),
        const SizedBox(height: Sp.sm),
        _Link(Icons.support_agent_rounded, 'Help and support', 'Questions, problems or a suspended app.', () => context.push('/help')),
        const SizedBox(height: Sp.xl),
        const PanelHeading('Good to know'),
        DsCard(
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
          child: Column(children: [
            for (var i = 0; i < _faq.length; i++) ...[
              if (i > 0) Divider(height: 1, color: Pal.line),
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                  childrenPadding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.md),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  leading: Icon(_faq[i].$1, color: Pal.accentText),
                  title: Text(_faq[i].$2, style: PTy.subtitle),
                  children: [Text(_faq[i].$3, style: PTy.body)],
                ),
              ),
            ],
          ]),
        ),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _Link(this.icon, this.title, this.subtitle, this.onTap);

  @override
  Widget build(BuildContext context) {
    return DsCard(
      onTap: onTap,
      child: Row(children: [
        DsIconBadge(icon, size: 44, tone: Pal.accent),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PTy.subtitle),
            Text(subtitle, style: PTy.small),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: Pal.mute),
      ]),
    );
  }
}
