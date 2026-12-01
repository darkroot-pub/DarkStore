import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_open_provider.dart';

/// "Promote your app on DarkStore": the big, easy-to-see door to the banner auction. It sits on a developer's
/// own profile, between the profile card and the Developer dashboard box. Hidden while the admin has the
/// auction switched OFF.
class AuctionPromoCard extends ConsumerWidget {
  const AuctionPromoCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(auctionOpenProvider).valueOrNull ?? true;
    if (!open) return const SizedBox.shrink();
    final gold = Pal.accentTextFor(Pal.gold, dark: Pal.dark, amoled: Pal.amoled);
    return Semantics(
      button: true,
      container: true,
      label: 'Promote your app on DarkStore. Ads dekho, points kamao, bid lagao aur Home banner jeeto. Open the banner auction.',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: Rd.card,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Pal.gold.withOpacity(Pal.dark ? .26 : .20),
                Pal.accent.withOpacity(Pal.dark ? .18 : .10),
              ],
            ),
            border: Border.all(color: Pal.gold.withOpacity(.6), width: 1.2),
            boxShadow: El.card,
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: Rd.card,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: Rd.card,
              onTap: () => context.push('/auction'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Hit.min),
                child: Padding(
                  padding: const EdgeInsets.all(Sp.lg),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      DsIconBadge(Icons.campaign_rounded, size: 46, tone: Pal.gold),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('BANNER AUCTION',
                              style: Ty.caption.copyWith(color: gold, letterSpacing: .8, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Promote your app on DarkStore', style: Ty.title),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: Sp.md),
                    Text(
                      'Ads dekho, points kamao aur bid lagakar jeeto Home page ka top banner. '
                      'Apne app ko sabse pehle sabko dikhao!',
                      style: Ty.body.copyWith(color: Pal.ink),
                    ),
                    const SizedBox(height: Sp.md),
                    Wrap(spacing: Sp.sm, runSpacing: Sp.xs + 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      _Step(1, 'Ads dekho'),
                      Icon(Icons.chevron_right_rounded, size: 18, color: Pal.mute),
                      _Step(2, 'Points kamao'),
                      Icon(Icons.chevron_right_rounded, size: 18, color: Pal.mute),
                      _Step(3, 'Bid lagao'),
                    ]),
                    const SizedBox(height: Sp.lg),
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: Hit.min),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Pal.accentFill, borderRadius: Rd.field),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('Abhi shuru karo',
                            style: TextStyle(color: Pal.onAccent, fontWeight: FontWeight.w800, fontSize: 15)),
                        SizedBox(width: Sp.sm),
                        Icon(Icons.arrow_forward_rounded, size: 20, color: Pal.onAccent),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;
  const _Step(this.number, this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2, vertical: Sp.xs + 1),
      decoration: BoxDecoration(
        color: Pal.surface.withOpacity(Pal.dark ? .55 : .75),
        borderRadius: Rd.chip,
        border: Border.all(color: Pal.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$number', style: Ty.label.copyWith(color: Pal.accentText, fontWeight: FontWeight.w900)),
        const SizedBox(width: Sp.xs + 1),
        Text(text, style: Ty.label),
      ]),
    );
  }
}
