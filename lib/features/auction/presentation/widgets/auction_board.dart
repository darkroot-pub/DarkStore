import 'package:flutter/material.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../data/auction_models.dart';
import 'auction_parts.dart';

/// The leaderboard: the winning places are marked, a line shows where winning stops, and a person who bid
/// but is outside the top 10 still sees their own row at the bottom.
class BoardCard extends StatelessWidget {
  final AuctionState state;
  const BoardCard({super.key, required this.state});

  BoardRow? _pinned(AuctionState s) {
    if (!s.hasBid || s.board.any((r) => r.mine)) return null;
    var name = '';
    var logo = '';
    for (final a in s.myApps) {
      if (a.id == s.myBidAppId) {
        name = a.name;
        logo = a.logo;
      }
    }
    return BoardRow(s.myBidRank, s.myBidAmount, '', name, logo, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final rows = s.board;
    final pinned = _pinned(s);
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.leaderboard_rounded, 'Leaderboard',
            trailing: rows.isEmpty ? null : Text('Top ${rows.length}', style: Ty.caption)),
        const SizedBox(height: Sp.xs),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.md),
            child: Text('No bids yet. Be the first: start from ${s.config.minBid} points and the top place is yours.',
                style: Ty.body),
          )
        else
          for (var i = 0; i < rows.length; i++) ...[
            _BoardTile(row: rows[i], winning: rows[i].rank <= s.slots),
            if (i + 1 == s.slots && i < rows.length - 1) _WinLine(slots: s.slots),
          ],
        if (pinned != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.xs),
            child: Center(child: Text('...', style: Ty.caption)),
          ),
          _BoardTile(row: pinned, winning: false),
        ],
      ]),
    );
  }
}

class _WinLine extends StatelessWidget {
  final int slots;
  const _WinLine({required this.slots});

  @override
  Widget build(BuildContext context) {
    final gold = Pal.accentTextFor(Pal.gold, dark: Pal.dark, amoled: Pal.amoled);
    return Padding(
      padding: const EdgeInsets.only(top: Sp.sm - 1),
      child: Semantics(
        label: slots == 1 ? 'Only the first place wins' : 'The first $slots places win',
        child: ExcludeSemantics(
          child: Row(children: [
            Expanded(child: Divider(height: 1, color: gold.withOpacity(.5))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              child: Text(slots == 1 ? 'Winning line' : 'Winning line  ·  top $slots win',
                  style: Ty.caption.copyWith(color: gold, fontWeight: FontWeight.w800)),
            ),
            Expanded(child: Divider(height: 1, color: gold.withOpacity(.5))),
          ]),
        ),
      ),
    );
  }
}

class _BoardTile extends StatelessWidget {
  final BoardRow row;
  final bool winning;
  const _BoardTile({required this.row, required this.winning});

  @override
  Widget build(BuildContext context) {
    final r = row;
    final gold = Pal.accentTextFor(Pal.gold, dark: Pal.dark, amoled: Pal.amoled);
    final who = r.mine ? (r.devName.isEmpty ? 'You' : '${r.devName} (you)') : r.devName;
    final label = 'Place ${r.rank}, ${r.appName.isEmpty ? 'app' : r.appName}'
        '${who.isEmpty ? '' : ' by $who'}, ${r.amount} points'
        '${winning ? ', in a winning place' : ''}';
    return Semantics(
      container: true,
      label: label,
      child: ExcludeSemantics(
        child: Container(
          margin: const EdgeInsets.only(top: Sp.sm - 2),
          padding: const EdgeInsets.symmetric(horizontal: Sp.md - 2, vertical: Sp.sm),
          decoration: BoxDecoration(
            color: r.mine ? Pal.accent.withOpacity(Pal.dark ? .16 : .10) : Colors.transparent,
            borderRadius: Rd.field,
            border: Border.all(color: r.mine ? Pal.accent.withOpacity(.55) : Pal.line),
          ),
          child: Row(children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: winning ? Pal.gold.withOpacity(Pal.dark ? .22 : .16) : Pal.field,
              ),
              child: Text('${r.rank}',
                  style: Ty.label.copyWith(color: winning ? gold : Pal.sub, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: Sp.md - 2),
            ClipRRect(
              borderRadius: Rd.of(Rd.sm - 2),
              child: SmartImage(r.appLogo, name: r.appName, width: 36, height: 36, radius: Rd.sm - 2, px: 96),
            ),
            const SizedBox(width: Sp.md - 2),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.appName.isEmpty ? 'App' : r.appName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.subtitle),
                if (who.isNotEmpty) Text(who, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.small),
              ]),
            ),
            const SizedBox(width: Sp.sm),
            Text('${r.amount}', style: Ty.subtitle.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(width: 3),
            Text('pts', style: Ty.caption),
          ]),
        ),
      ),
    );
  }
}

class HallCard extends StatelessWidget {
  final List<HallRow> rows;
  const HallCard({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle(Icons.emoji_events_rounded, 'Recent winners'),
        const SizedBox(height: Sp.sm),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.xs),
            child: Row(children: [
              Icon(Icons.workspace_premium_rounded, color: Pal.gold, size: 20),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Text('${r.appName.isEmpty ? 'App' : r.appName}  ·  ${r.devName}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.body.copyWith(color: Pal.ink)),
              ),
              Text('${r.amount} pts', style: Ty.small),
            ]),
          ),
      ]),
    );
  }
}
