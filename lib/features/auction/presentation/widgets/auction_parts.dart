import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/services/notifier_api.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../data/auction_models.dart';

/// "6d 04h", "3h 12m", "45s".
String leftText(int seconds) {
  if (seconds <= 0) return 'ended';
  final d = seconds ~/ 86400;
  final h = (seconds % 86400) ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final x = seconds % 60;
  if (d > 0) return '${d}d ${h.toString().padLeft(2, '0')}h';
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
  if (m > 0) return '${m}m ${x.toString().padLeft(2, '0')}s';
  return '${x}s';
}

const _gold = Color(0xFFF5B301);

class AuctionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? border;
  const AuctionCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.border});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border ?? Pal.line),
      ),
      child: child,
    );
  }
}

class CardTitle extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? trailing;
  const CardTitle(this.icon, this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Icon(icon, size: 20, color: Pal.accent),
      const SizedBox(width: 8),
      Expanded(
        child: Text(text, style: TextStyle(color: Pal.ink, fontSize: 15.5, fontWeight: FontWeight.w800)),
      ),
      if (trailing != null) trailing!,
    ]);
  }
}

class InfoCard extends StatelessWidget {
  final IconData icon;
  final String text;
  const InfoCard({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return AuctionCard(
      child: Row(children: [
        Icon(icon, color: Pal.sub),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: TextStyle(color: Pal.sub, height: 1.4))),
      ]),
    );
  }
}

class RetryBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const RetryBox({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_rounded, size: 40, color: Pal.sub),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: Pal.sub)),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onRetry, child: const Text('Try again')),
        ]),
      ),
    );
  }
}

/// Title, intro and the admin's demo pictures (what the banner looks like on Home).
class IntroCard extends StatelessWidget {
  final AuctionConfig config;
  const IntroCard({super.key, required this.config});

  void _zoom(BuildContext context, AuctionDemo d) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(children: [
          InteractiveViewer(child: SmartImage(d.url, width: double.infinity, radius: 0, px: 1400)),
          Positioned(
            right: 4,
            top: 4,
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

  @override
  Widget build(BuildContext context) {
    return AuctionCard(
      border: _gold.withOpacity(.45),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _gold.withOpacity(.16), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.campaign_rounded, color: _gold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Win the Home banner',
                style: TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
          ),
        ]),
        if (config.intro.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(config.intro, style: TextStyle(color: Pal.sub, height: 1.45)),
        ],
        if (config.demos.isNotEmpty) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: config.demos.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (ctx, i) {
                final d = config.demos[i];
                return GestureDetector(
                  onTap: () => _zoom(ctx, d),
                  child: SizedBox(
                    width: 240,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SmartImage(d.url, width: 240, height: 118, radius: 14, px: 700),
                      ),
                      if (d.caption.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(d.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Pal.sub, fontSize: 12)),
                        ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ],
      ]),
    );
  }
}

class RoundCard extends StatelessWidget {
  final AuctionState state;
  const RoundCard({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final s = state;
    if (!s.hasRound) {
      return const InfoCard(
          icon: Icons.hourglass_empty_rounded,
          text: 'No round is open right now. A new round starts soon.');
    }
    final endsAt = s.fetchedAt.add(Duration(seconds: s.secondsLeft));
    return AuctionCard(
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ROUND ${s.roundId} ENDS IN',
                style: TextStyle(color: Pal.sub, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .6)),
            const SizedBox(height: 4),
            Countdown(endsAt: endsAt),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(s.slots == 1 ? '1 banner slot' : '${s.slots} banner slots',
              style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
          Text('Shown ${s.config.showDays} days', style: TextStyle(color: Pal.sub, fontSize: 12)),
        ]),
      ]),
    );
  }
}

class Countdown extends StatefulWidget {
  final DateTime endsAt;
  const Countdown({super.key, required this.endsAt});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.endsAt.difference(DateTime.now()).inSeconds;
    return Text(leftText(left),
        style: TextStyle(color: Pal.ink, fontSize: 26, fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

class PointsCard extends StatelessWidget {
  final AuctionState state;
  final bool watching;
  final VoidCallback onWatch;
  const PointsCard({super.key, required this.state, required this.watching, required this.onWatch});

  @override
  Widget build(BuildContext context) {
    final s = state;
    final need = s.minAds;
    final have = s.adsWatched.clamp(0, need);
    final capped = s.adsToday >= s.config.maxAdsPerDay;
    final can = s.loggedIn && s.hasRound && !capped && !watching;
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.stars_rounded, 'Your points',
            trailing: Text('${s.balance}',
                style: const TextStyle(color: _gold, fontSize: 24, fontWeight: FontWeight.w900))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: need == 0 ? 1 : have / need,
                minHeight: 9,
                backgroundColor: Pal.line,
                color: s.canBid ? const Color(0xFF22C55E) : Pal.accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('$have / $need ads', style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
        const SizedBox(height: 6),
        Text(
          s.canBid
              ? 'Bidding is unlocked. More ads = more points to bid.'
              : 'Watch at least $need ads this round to unlock bidding. Each ad gives ${s.config.pointsPerAd} points.',
          style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: can ? onWatch : null,
            icon: watching
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                : const Icon(Icons.play_circle_fill_rounded),
            label: Text(watching
                ? 'Loading ad...'
                : !s.loggedIn
                    ? 'Sign in to take part'
                    : !s.hasRound
                        ? 'No open round'
                        : capped
                            ? 'Daily limit reached (${s.config.maxAdsPerDay} ads)'
                            : 'Watch an ad  +${s.config.pointsPerAd} points'),
          ),
        ),
        if (s.loggedIn)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Ads today: ${s.adsToday} / ${s.config.maxAdsPerDay}',
                style: TextStyle(color: Pal.sub, fontSize: 11.5)),
          ),
      ]),
    );
  }
}

class BidCard extends StatefulWidget {
  final AuctionState state;
  final VoidCallback onChanged;
  final void Function(String) onToast;
  const BidCard({super.key, required this.state, required this.onChanged, required this.onToast});

  @override
  State<BidCard> createState() => _BidCardState();
}

class _BidCardState extends State<BidCard> {
  final _amount = TextEditingController();
  String? _appId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _seed();
  }

  @override
  void didUpdateWidget(covariant BidCard old) {
    super.didUpdateWidget(old);
    if (old.state.myBidAmount != widget.state.myBidAmount) _seed();
  }

  void _seed() {
    final s = widget.state;
    _appId = s.myBidAppId.isNotEmpty
        ? s.myBidAppId
        : (s.myApps.isNotEmpty ? s.myApps.first.id : null);
    final next = s.hasBid ? s.myBidAmount + s.config.bidStep : s.config.minBid;
    _amount.text = '$next';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _bid() async {
    final amount = int.tryParse(_amount.text.trim()) ?? 0;
    if (_appId == null || amount <= 0) {
      widget.onToast('Pick your app and enter a bid.');
      return;
    }
    setState(() => _busy = true);
    final r = await NotifierApi.instance.post('/auction/bid', {'appId': _appId, 'amount': amount});
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onToast(r['ok'] == true ? 'Bid placed: $amount points.' : '${r['message'] ?? 'Could not place the bid.'}');
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    String? lock;
    if (!s.loggedIn) {
      lock = 'Sign in to bid.';
    } else if (!s.hasRound) {
      lock = 'Bidding opens when the next round starts.';
    } else if (s.myApps.isEmpty) {
      lock = 'You need a live app on DarkStore to bid. Publish one first.';
    } else if (!s.canBid) {
      lock = 'Watch ${s.adsLeft} more ad${s.adsLeft == 1 ? '' : 's'} to unlock bidding.';
    }
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.gavel_rounded, 'Your bid',
            trailing: s.hasBid
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: (s.myBidRank <= s.slots ? const Color(0xFF22C55E) : Pal.accent).withOpacity(.15),
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(
                        s.myBidRank <= s.slots ? 'Winning  #${s.myBidRank}' : 'Rank #${s.myBidRank}',
                        style: TextStyle(
                            color: s.myBidRank <= s.slots ? const Color(0xFF22C55E) : Pal.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 12)),
                  )
                : null),
        const SizedBox(height: 10),
        if (lock != null)
          Text(lock, style: TextStyle(color: Pal.sub, height: 1.4))
        else ...[
          DropdownButtonFormField<String>(
            value: s.myApps.any((a) => a.id == _appId) ? _appId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'App to promote', border: OutlineInputBorder()),
            items: [
              for (final a in s.myApps)
                DropdownMenuItem(value: a.id, child: Text(a.name.isEmpty ? a.id : a.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: _busy ? null : (v) => setState(() => _appId = v),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
            decoration: InputDecoration(
              labelText: 'Points to bid',
              helperText: s.hasBid
                  ? 'You can only raise your bid (by at least ${s.config.bidStep}). You have ${s.balance} points.'
                  : 'Minimum ${s.config.minBid}. You have ${s.balance} points.',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _bid,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : const Icon(Icons.gavel_rounded),
              label: Text(s.hasBid ? 'Raise my bid' : 'Place bid'),
            ),
          ),
          const SizedBox(height: 6),
          Text('Points are only spent if you win. If you lose, you keep them.',
              style: TextStyle(color: Pal.sub, fontSize: 12)),
        ],
      ]),
    );
  }
}

class BoardCard extends StatelessWidget {
  final AuctionState state;
  const BoardCard({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final rows = state.board;
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle(Icons.leaderboard_rounded, 'Leaderboard'),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Text('No bids yet. Be the first!', style: TextStyle(color: Pal.sub))
        else
          for (final r in rows)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: r.mine ? Pal.accent.withOpacity(.12) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: r.mine ? Pal.accent.withOpacity(.5) : Pal.line),
              ),
              child: Row(children: [
                SizedBox(
                  width: 28,
                  child: Text('#${r.rank}',
                      style: TextStyle(
                          color: r.rank <= state.slots ? _gold : Pal.sub, fontWeight: FontWeight.w900)),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SmartImage(r.appLogo, name: r.appName, width: 34, height: 34, radius: 8, px: 96),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.appName.isEmpty ? 'App' : r.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
                    Text(r.mine ? '${r.devName} (you)' : r.devName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Pal.sub, fontSize: 12)),
                  ]),
                ),
                Text('${r.amount}', style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(width: 3),
                Text('pts', style: TextStyle(color: Pal.sub, fontSize: 11)),
              ]),
            ),
      ]),
    );
  }
}

/// Admin-written steps (with optional pictures); built-in steps when the admin wrote none.
class HowItWorks extends StatelessWidget {
  final AuctionConfig config;
  const HowItWorks({super.key, required this.config});

  static List<AuctionStep> builtIn(AuctionConfig c) => [
        AuctionStep('Watch ads', 'Every ad you watch gives ${c.pointsPerAd} points. Watch at least ${c.minAds} ads in a round to unlock bidding.', ''),
        AuctionStep('Place your bid', 'Pick one of your live apps and bid points (minimum ${c.minBid}). You can raise your bid until the round ends.', ''),
        AuctionStep('Highest bid wins', 'When the round ends (${c.roundDays} days) the highest bid wins the banner. Winners pay their bid; everyone else keeps their points.', ''),
        AuctionStep('Upload your banner', 'The winner uploads a banner picture within ${c.submitHours} hours. After a quick approval it shows on Home for ${c.showDays} days and opens your app.', ''),
      ];

  @override
  Widget build(BuildContext context) {
    final steps = config.steps.isNotEmpty ? config.steps : builtIn(config);
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle(Icons.help_outline_rounded, 'How it works'),
        const SizedBox(height: 10),
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Pal.accent.withOpacity(.15), shape: BoxShape.circle),
                child: Text('${i + 1}', style: TextStyle(color: Pal.accent, fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (steps[i].title.isNotEmpty)
                    Text(steps[i].title, style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w800)),
                  if (steps[i].body.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(steps[i].body, style: TextStyle(color: Pal.sub, height: 1.4, fontSize: 13)),
                    ),
                  if (steps[i].image.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SmartImage(steps[i].image, width: double.infinity, height: 150, radius: 14, px: 900),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
        if (config.bannerSize.isNotEmpty) ...[
          Divider(color: Pal.line),
          Text('Banner picture: ${config.bannerSize}', style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.4)),
        ],
        if (config.rules.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(config.rules, style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.4)),
        ],
      ]),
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
        const SizedBox(height: 8),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              const Icon(Icons.workspace_premium_rounded, color: _gold, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${r.appName.isEmpty ? 'App' : r.appName}  ·  ${r.devName}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Pal.ink)),
              ),
              Text('${r.amount} pts', style: TextStyle(color: Pal.sub, fontSize: 12)),
            ]),
          ),
      ]),
    );
  }
}
