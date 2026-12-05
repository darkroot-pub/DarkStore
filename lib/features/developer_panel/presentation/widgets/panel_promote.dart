import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../panel_text.dart';
import '../../../../widgets/ui_kit.dart';
import '../../../auction/presentation/widgets/auction_promo_card.dart';
import '../../data/dev_panel_logic.dart';
import 'panel_parts.dart';

/// Promote: the banner auction, and how complete each store page is (what is still missing, with a shortcut to fix it).
class PanelPromote extends StatelessWidget {
  final List<AppModel> apps;
  const PanelPromote({super.key, required this.apps});

  @override
  Widget build(BuildContext context) {
    // Only apps people can see (or will see) have a store page worth polishing.
    final pages = apps.where((a) {
      final s = devAppState(a);
      return s == DevAppState.live || s == DevAppState.upcoming || s == DevAppState.onHold;
    }).toList()
      ..sort((a, b) => listingStrength(a).percent.compareTo(listingStrength(b).percent));
    return ListView(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl + Sp.xxl),
      children: [
        const AuctionPromoCard(),
        const SizedBox(height: Sp.xl),
        const PanelHeading('Make your store page stronger',
            subtitle: 'People decide in a few seconds. A complete page gets more installs.'),
        if (pages.isEmpty)
          const PanelNote(
            icon: Icons.info_outline_rounded,
            tone: Color(0xFF64748B),
            text: 'Once an app is live you will see here what is still missing on its page.',
          )
        else
          for (final a in pages)
            Padding(padding: const EdgeInsets.only(bottom: Sp.md), child: _StrengthCard(app: a)),
      ],
    );
  }
}

class _StrengthCard extends StatelessWidget {
  final AppModel app;
  const _StrengthCard({required this.app});

  @override
  Widget build(BuildContext context) {
    final s = listingStrength(app);
    final pct = s.percent;
    final tone = pct >= 100
        ? Pal.success
        : pct >= 60
            ? Pal.warning
            : Pal.danger;
    final fg = Pal.accentTextFor(tone, dark: Pal.dark, amoled: Pal.amoled);
    final missing = s.missing;
    return DsCard(
      padding: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PTy.subtitle)),
          Text('$pct%', style: PTy.title.copyWith(color: fg)),
        ]),
        const SizedBox(height: Sp.sm),
        Semantics(
          label: 'Store page is $pct percent complete',
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: Rd.chip,
              child: LinearProgressIndicator(value: pct / 100, minHeight: 8, backgroundColor: Pal.line, color: tone),
            ),
          ),
        ),
        const SizedBox(height: Sp.md),
        if (missing.isEmpty)
          Row(children: [
            Icon(Icons.verified_rounded, size: 18, color: Pal.success),
            const SizedBox(width: Sp.sm),
            Expanded(child: Text('Complete. Nothing is missing.', style: PTy.small)),
          ])
        else ...[
          for (final m in missing.take(4))
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.xs + 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.radio_button_unchecked_rounded, size: 16, color: Pal.mute),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${m.label}. ', style: PTy.small.copyWith(color: Pal.ink, fontWeight: FontWeight.w700)),
                    TextSpan(text: m.hint, style: PTy.small),
                  ])),
                ),
              ]),
            ),
          if (missing.length > 4) Text('and ${missing.length - 4} more', style: PTy.caption),
          const SizedBox(height: Sp.sm),
          OutlinedButton.icon(
            onPressed: () => context.push('/submit?update=${app.id}&mode=edit'),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Improve this page'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, Hit.min)),
          ),
        ],
      ]),
    );
  }
}
