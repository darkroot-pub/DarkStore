import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_logic.dart';
import '../../data/auction_models.dart';
import '../../data/auction_service.dart';
import 'auction_parts.dart';

class _HeroText {
  final String pill, headline, body;
  final IconData icon;
  final Color tone;
  const _HeroText({required this.pill, required this.headline, required this.body, required this.icon, required this.tone});
}

String _plural(int n, String one, String many) => n == 1 ? one : many;

/// "You are 40 points short: about 4 more ads." (empty when the person can afford [amount]).
String _shortNote(AuctionState s, int amount) {
  final short = AuctionRules.shortBy(s, amount);
  if (short <= 0) return '';
  final ads = AuctionRules.adsFor(short, s.config.pointsPerAd);
  return ' You are $short points short: about $ads more ${_plural(ads, 'ad', 'ads')}.';
}

_HeroText _heroText(AuctionState s, AuctionPhase p) {
  final c = s.config;
  switch (p) {
    case AuctionPhase.closed:
      return _HeroText(
          pill: 'Closed',
          icon: Icons.pause_circle_outline_rounded,
          tone: Pal.mute,
          headline: 'The auction is closed right now',
          body: 'Please check back later.');
    case AuctionPhase.signedOut:
      return _HeroText(
          pill: 'Sign in',
          icon: Icons.login_rounded,
          tone: Pal.info,
          headline: 'Sign in to join the auction',
          body: 'Watch ads, earn points and bid for the banner on the Home page.');
    case AuctionPhase.noRound:
      return _HeroText(
          pill: 'Waiting',
          icon: Icons.hourglass_empty_rounded,
          tone: Pal.mute,
          headline: 'The next round starts soon',
          body: 'Bidding opens as soon as a new round begins. Come back in a little while.');
    case AuctionPhase.noApps:
      return _HeroText(
          pill: 'App needed',
          icon: Icons.apps_rounded,
          tone: Pal.warning,
          headline: 'Publish an app to bid',
          body: 'Only developers with a live app on DarkStore can bid. You can already earn points.');
    case AuctionPhase.needAds:
      return _HeroText(
          pill: '${s.adsLeft} ${_plural(s.adsLeft, 'ad', 'ads')} to go',
          icon: Icons.lock_outline_rounded,
          tone: Pal.info,
          headline: 'Watch ${s.adsLeft} more ${_plural(s.adsLeft, 'ad', 'ads')} to unlock bidding',
          body: 'Every ad gives ${c.pointsPerAd} points. Points are only spent if you win.');
    case AuctionPhase.canBid:
      {
        final lead = AuctionRules.bidToLead(s);
        return _HeroText(
            pill: 'Bidding open',
            icon: Icons.gavel_rounded,
            tone: Pal.success,
            headline: 'Bidding is unlocked',
            body: (s.board.isEmpty
                    ? 'Nobody has bid yet. Start from ${c.minBid} points and take the lead.'
                    : 'Bid $lead points or more to take a winning place.') +
                _shortNote(s, lead));
      }
    case AuctionPhase.winning:
      return _HeroText(
          pill: 'Winning #${s.myBidRank}',
          icon: Icons.emoji_events_rounded,
          tone: Pal.success,
          headline: 'You are winning!',
          body: 'Your bid of ${s.myBidAmount} points holds a winning place. Others can still outbid you before the round ends.');
    case AuctionPhase.outbid:
      {
        final lead = AuctionRules.bidToLead(s);
        return _HeroText(
            pill: 'Rank #${s.myBidRank}',
            icon: Icons.trending_up_rounded,
            tone: Pal.warning,
            headline: 'You are not in a winning place yet',
            body: 'Bid $lead points or more to take one.${_shortNote(s, lead)}');
      }
  }
}

/// The top of the page: how long the round lasts, where the person stands, and the one thing to do next.
class HeroCard extends StatelessWidget {
  final AuctionState state;
  final VoidCallback onBid;
  final VoidCallback onEnded;
  const HeroCard({super.key, required this.state, required this.onBid, required this.onEnded});

  @override
  Widget build(BuildContext context) {
    final s = state;
    final phase = AuctionRules.phase(s);
    final v = _heroText(s, phase);
    final endsAt = s.fetchedAt.add(Duration(seconds: s.secondsLeft));
    final canGoBid = phase == AuctionPhase.canBid || phase == AuctionPhase.winning || phase == AuctionPhase.outbid;
    final tone = phase == AuctionPhase.winning
        ? Pal.success
        : phase == AuctionPhase.outbid
            ? Pal.warning
            : null;
    return AuctionCard(
      tone: tone,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: s.hasRound && s.enabled
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ROUND ${s.roundId} ENDS IN', style: Ty.caption.copyWith(letterSpacing: .6, fontWeight: FontWeight.w700)),
                    Countdown(endsAt: endsAt, onEnded: onEnded),
                  ])
                : Text('BANNER AUCTION', style: Ty.caption.copyWith(letterSpacing: .6, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: Sp.sm),
          DsPill(v.pill, tone: v.tone, icon: v.icon),
        ]),
        const SizedBox(height: Sp.md),
        Semantics(header: true, child: Text(v.headline, style: Ty.title)),
        const SizedBox(height: Sp.xs),
        Text(v.body, style: Ty.body),
        if (phase == AuctionPhase.signedOut) ...[
          const SizedBox(height: Sp.lg),
          FilledButton.icon(
            onPressed: () => context.push('/login'),
            icon: const Icon(Icons.login_rounded),
            label: const Text('Sign in'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
          ),
        ] else if (canGoBid) ...[
          const SizedBox(height: Sp.lg),
          FilledButton.icon(
            onPressed: onBid,
            icon: const Icon(Icons.gavel_rounded),
            label: Text(phase == AuctionPhase.canBid ? 'Place my bid' : 'Raise my bid'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
          ),
        ],
        if (s.enabled && s.hasRound) ...[
          const SizedBox(height: Sp.lg),
          Row(children: [
            if (s.loggedIn) ...[
              Expanded(child: StatTile(icon: Icons.stars_rounded, label: 'Your points', value: '${s.balance}', tone: Pal.gold)),
              const SizedBox(width: Sp.sm),
              Expanded(
                  child: StatTile(
                      icon: Icons.ondemand_video_rounded,
                      label: 'Ads this round',
                      value: '${s.adsWatched > s.minAds ? s.minAds : s.adsWatched}/${s.minAds}')),
              const SizedBox(width: Sp.sm),
            ],
            Expanded(
                child: StatTile(
                    icon: Icons.view_carousel_rounded,
                    label: 'Banner ${_plural(s.slots, 'slot', 'slots')}',
                    value: '${s.slots}',
                    note: '${s.config.showDays} days on Home')),
          ]),
        ],
      ]),
    );
  }
}

/// Earn points: progress to unlock bidding, the watch button and the result of the last ad.
class EarnCard extends StatelessWidget {
  final AuctionState state;
  final bool watching;
  final AdResult? result;
  final VoidCallback onWatch;
  const EarnCard({super.key, required this.state, required this.watching, required this.result, required this.onWatch});

  @override
  Widget build(BuildContext context) {
    final s = state;
    final need = s.minAds;
    final have = s.adsWatched > need ? need : s.adsWatched;
    final capped = s.adsToday >= s.config.maxAdsPerDay;
    final can = s.loggedIn && s.hasRound && !capped && !watching;
    final r = result;
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.stars_rounded, 'Earn points',
            trailing: Text('${s.balance} pts', style: Ty.title.copyWith(color: Pal.gold))),
        const SizedBox(height: Sp.md),
        Semantics(
          label: 'Ads watched this round: $have of $need',
          child: ExcludeSemantics(
            child: Row(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: Rd.chip,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: need == 0 ? 1 : have / need),
                    duration: Mo.slow,
                    curve: Mo.out,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 10,
                      backgroundColor: Pal.line,
                      color: s.canBid ? Pal.success : Pal.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Sp.md),
              Text('$have / $need ads', style: Ty.label),
            ]),
          ),
        ),
        const SizedBox(height: Sp.sm),
        Text(
          s.canBid
              ? 'Bidding is unlocked. More ads mean more points to bid.'
              : 'Watch $need ads in this round to unlock bidding. Each ad gives ${s.config.pointsPerAd} points.',
          style: Ty.small,
        ),
        if (r != null) ...[
          const SizedBox(height: Sp.md),
          InfoNote(
            live: true,
            icon: r.status == AdStatus.granted
                ? Icons.check_circle_rounded
                : r.status == AdStatus.pending
                    ? Icons.hourglass_top_rounded
                    : Icons.info_outline_rounded,
            tone: r.status == AdStatus.granted
                ? Pal.success
                : r.status == AdStatus.pending
                    ? Pal.info
                    : Pal.warning,
            text: r.message,
          ),
        ],
        const SizedBox(height: Sp.md),
        FilledButton.icon(
          onPressed: can ? onWatch : null,
          icon: watching
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : const Icon(Icons.play_circle_fill_rounded),
          label: Text(watching
              ? 'Loading ad...'
              : !s.hasRound
                  ? 'No open round'
                  : capped
                      ? 'Daily limit reached (${s.config.maxAdsPerDay} ads)'
                      : 'Watch an ad  +${s.config.pointsPerAd} points'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
        ),
        const SizedBox(height: Sp.sm),
        Text(
          capped
              ? 'The limit renews as you go: each ad frees up again 24 hours after you watched it.'
              : 'Ads today: ${s.adsToday} / ${s.config.maxAdsPerDay}',
          style: Ty.caption,
        ),
      ]),
    );
  }
}
