import 'package:flutter/material.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../data/auction_models.dart';
import 'auction_parts.dart';

/// Steps shown when the admin wrote none of their own.
List<AuctionStep> builtInSteps(AuctionConfig c) => [
      AuctionStep('Watch ads', 'Every ad you watch gives ${c.pointsPerAd} points. Watch at least ${c.minAds} ads in a round to unlock bidding.', ''),
      AuctionStep('Place your bid', 'Pick one of your live apps and bid points (minimum ${c.minBid}). You can raise your bid until the round ends.', ''),
      AuctionStep('Highest bid wins', 'When the round ends (${c.roundDays} days) the highest bid wins the banner. Winners pay their bid; everyone else keeps their points.', ''),
      AuctionStep('Upload your banner', 'The winner uploads a banner picture within ${c.submitHours} hours. After a quick approval it shows on Home for ${c.showDays} days and opens your app.', ''),
    ];

/// "How it works": the admin's intro, demo pictures and steps. It opens by itself for a newcomer and stays
/// folded for someone who already takes part, so the live parts of the page come first.
class AboutCard extends StatelessWidget {
  final AuctionConfig config;
  final bool initiallyExpanded;
  const AboutCard({super.key, required this.config, required this.initiallyExpanded});

  void _zoom(BuildContext context, AuctionDemo d) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(Sp.md),
        child: Stack(children: [
          InteractiveViewer(child: SmartImage(d.url, width: double.infinity, radius: 0, px: 1400)),
          Positioned(
            right: Sp.xs,
            top: Sp.xs,
            child: IconButton(
              tooltip: 'Close',
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _demos(BuildContext context) {
    return SizedBox(
      height: 158,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: config.demos.length,
        separatorBuilder: (_, __) => const SizedBox(width: Sp.md - 2),
        itemBuilder: (ctx, i) {
          final d = config.demos[i];
          return Semantics(
            button: true,
            label: d.caption.isEmpty ? 'Enlarge example picture' : 'Enlarge example picture: ${d.caption}',
            child: InkWell(
              borderRadius: Rd.of(Rd.md),
              onTap: () => _zoom(ctx, d),
              child: SizedBox(
                width: 250,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ClipRRect(
                    borderRadius: Rd.of(Rd.md),
                    child: SmartImage(d.url, width: 250, height: 124, radius: Rd.md, px: 700),
                  ),
                  if (d.caption.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: Sp.xs),
                      child: Text(d.caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.caption),
                    ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _step(int number, AuctionStep step) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.lg - 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Pal.accent.withOpacity(Pal.dark ? .22 : .15), shape: BoxShape.circle),
          child: Text('$number', style: Ty.label.copyWith(color: Pal.accentText, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (step.title.isNotEmpty) Text(step.title, style: Ty.subtitle),
            if (step.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(step.body, style: Ty.body),
              ),
            if (step.image.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Sp.sm),
                child: ClipRRect(
                  borderRadius: Rd.of(Rd.md),
                  child: SmartImage(step.image, width: double.infinity, height: 150, radius: Rd.md, px: 900),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = config.steps.isNotEmpty ? config.steps : builtInSteps(config);
    return AuctionCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: Rd.card,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            tilePadding: const EdgeInsets.symmetric(horizontal: Sp.lg),
            childrenPadding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.lg),
            shape: const Border(),
            collapsedShape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            leading: Icon(Icons.help_outline_rounded, color: Pal.accentText),
            title: Text('How it works', style: Ty.subtitle),
            subtitle: Text('Win the Home banner for your app', style: Ty.small),
            children: [
              if (config.intro.isNotEmpty) Text(config.intro, style: Ty.body),
              if (config.demos.isNotEmpty) ...[
                const SizedBox(height: Sp.md),
                _demos(context),
              ],
              const SizedBox(height: Sp.lg),
              for (var i = 0; i < steps.length; i++) _step(i + 1, steps[i]),
              if (config.bannerSize.isNotEmpty) ...[
                Divider(color: Pal.line),
                const SizedBox(height: Sp.xs),
                Text('Banner picture: ${config.bannerSize}', style: Ty.small),
              ],
              if (config.rules.isNotEmpty) ...[
                const SizedBox(height: Sp.sm),
                Text(config.rules, style: Ty.small),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
