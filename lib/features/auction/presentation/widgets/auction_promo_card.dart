import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_open_provider.dart';

/// "Promote your app on DarkStore": the door to the banner auction, on a developer's own profile and in the
/// Developer panel. A calm card (neutral surface, one gold accent): what it is, the three steps, one button.
/// Hidden while the admin has the auction switched OFF.
class AuctionPromoCard extends ConsumerWidget {
  const AuctionPromoCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(auctionOpenProvider).valueOrNull ?? true;
    if (!open) return const SizedBox.shrink();
    final gold = Pal.accentTextFor(Pal.gold, dark: Pal.dark, amoled: Pal.amoled);
    return DsCard(
      onTap: () => context.push('/auction'),
      semanticLabel:
          'Banner auction. Promote your app on DarkStore. Ads dekho, points kamao aur bid lagakar Home ka top banner jeeto. Open the banner auction.',
      color: Color.alphaBlend(Pal.gold.withOpacity(Pal.dark ? .10 : .07), Pal.surface),
      padding: const EdgeInsets.all(Sp.lg),
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: Pal.gold.withOpacity(Pal.dark ? .24 : .18), borderRadius: Rd.field),
              child: Icon(Icons.campaign_rounded, size: 22, color: gold),
            ),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('BANNER AUCTION',
                    style: Ty.caption.copyWith(color: gold, letterSpacing: .8, fontWeight: FontWeight.w800, fontSize: 11)),
                Text('Promote your app on DarkStore',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: Ty.subtitle.copyWith(fontSize: 15.5)),
              ]),
            ),
          ]),
          const SizedBox(height: Sp.sm + 2),
          Text('Ads dekho, points kamao aur bid lagakar Home ka top banner jeeto.',
              style: Ty.small.copyWith(fontSize: 13, color: Pal.sub)),
          const SizedBox(height: Sp.md),
          Wrap(spacing: Sp.sm, runSpacing: Sp.xs + 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const _Step(1, 'Ads dekho'),
            Icon(Icons.chevron_right_rounded, size: 16, color: Pal.mute),
            const _Step(2, 'Points kamao'),
            Icon(Icons.chevron_right_rounded, size: 16, color: Pal.mute),
            const _Step(3, 'Bid lagao'),
          ]),
          const SizedBox(height: Sp.md),
          FilledButton(
            onPressed: () => context.push('/auction'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(borderRadius: Rd.field),
              textStyle: Ty.label.copyWith(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Abhi shuru karo'),
              SizedBox(width: Sp.sm),
              Icon(Icons.arrow_forward_rounded, size: 18),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// One numbered step: a small round number and a short word, no box around it.
class _Step extends StatelessWidget {
  final int number;
  final String text;
  const _Step(this.number, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Pal.accent.withOpacity(Pal.dark ? .25 : .14), shape: BoxShape.circle),
        child: Text('$number', style: Ty.caption.copyWith(color: Pal.accentText, fontWeight: FontWeight.w900, fontSize: 11)),
      ),
      const SizedBox(width: Sp.xs + 2),
      Text(text, style: Ty.label.copyWith(fontSize: 12.5)),
    ]);
  }
}
