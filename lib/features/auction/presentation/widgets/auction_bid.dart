import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/services/notifier_api.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_logic.dart';
import '../../data/auction_models.dart';
import 'auction_parts.dart';

/// Place or raise a bid. The rules are explained before tapping (inline errors, quick amounts, what it costs),
/// and the bid is confirmed once, because a bid can be raised but never lowered.
class BidCard extends StatefulWidget {
  final AuctionState state;
  final VoidCallback onChanged;
  const BidCard({super.key, required this.state, required this.onChanged});

  @override
  State<BidCard> createState() => _BidCardState();
}

class _BidCardState extends State<BidCard> {
  final _amount = TextEditingController();
  String? _appId;
  bool _busy = false;
  String _okNote = '';
  String _failNote = '';

  @override
  void initState() {
    super.initState();
    _seed();
  }

  @override
  void didUpdateWidget(covariant BidCard old) {
    super.didUpdateWidget(old);
    if (old.state.myBidAmount != widget.state.myBidAmount || old.state.roundId != widget.state.roundId) _seed();
  }

  void _seed() {
    final s = widget.state;
    final mine = s.myBidAppId;
    _appId = (mine.isNotEmpty && s.myApps.any((a) => a.id == mine))
        ? mine
        : (s.myApps.isNotEmpty ? s.myApps.first.id : null);
    // the safe default is the lowest allowed bid; "Take the lead" is one tap away
    _amount.text = '${AuctionRules.lowestBid(s)}';
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  String _appName(String? id) {
    for (final a in widget.state.myApps) {
      if (a.id == id) return a.name.isEmpty ? a.id : a.name;
    }
    return 'your app';
  }

  void _setAmount(int v) {
    final text = '$v';
    setState(() {
      _amount.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
      _okNote = '';
      _failNote = '';
    });
  }

  Future<void> _bid() async {
    final s = widget.state;
    final amount = int.tryParse(_amount.text.trim());
    final problem = AuctionRules.bidProblem(s, amount: amount, appId: _appId);
    if (problem != null || amount == null) {
      setState(() {
        _failNote = problem ?? 'Enter how many points to bid.';
        _okNote = '';
      });
      return;
    }
    final name = _appName(_appId);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.hasBid ? 'Raise your bid?' : 'Place this bid?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$amount points for $name', style: Ty.subtitle),
          const SizedBox(height: Sp.md),
          const _Bullet('You can raise your bid later, but never lower it.'),
          const _Bullet('Points are taken only if you win. If you lose, you keep them.'),
          _Bullet('If you win, you upload your banner within ${s.config.submitHours} hours.'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(s.hasBid ? 'Raise bid' : 'Place bid')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _okNote = '';
      _failNote = '';
    });
    final r = await NotifierApi.instance.post('/auction/bid', {'appId': _appId, 'amount': amount});
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r['ok'] == true) {
        _okNote = 'Bid placed: $amount points for $name.';
      } else {
        _failNote = '${r['message'] ?? 'Could not place the bid.'}';
      }
    });
    if (r['ok'] == true) PerfSettings.tick();
    widget.onChanged();
  }

  Widget _appPicker(AuctionState s) {
    if (s.myApps.length == 1) {
      final a = s.myApps.first;
      return Row(children: [
        ClipRRect(
          borderRadius: Rd.of(Rd.sm),
          child: SmartImage(a.logo, name: a.name, width: 40, height: 40, radius: Rd.sm, px: 112),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('App to promote', style: Ty.caption),
            Text(a.name.isEmpty ? a.id : a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.subtitle),
          ]),
        ),
      ]);
    }
    return DropdownButtonFormField<String>(
      value: s.myApps.any((a) => a.id == _appId) ? _appId : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: 'App to promote', border: OutlineInputBorder(borderRadius: Rd.field)),
      items: [
        for (final a in s.myApps)
          DropdownMenuItem(value: a.id, child: Text(a.name.isEmpty ? a.id : a.name, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: _busy ? null : (v) => setState(() => _appId = v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    String? lock;
    if (!s.loggedIn) {
      lock = 'Sign in to bid.';
    } else if (!s.hasRound) {
      lock = 'Bidding opens when the next round starts.';
    } else if (s.myApps.isEmpty && !s.hasBid) {
      lock = 'You need a live app on DarkStore to bid. Publish one first.';
    } else if (!s.canBid) {
      lock = 'Watch ${s.adsLeft} more ad${s.adsLeft == 1 ? '' : 's'} to unlock bidding.';
    }
    if (lock != null) {
      return AuctionCard(
        child: Row(children: [
          Icon(Icons.lock_outline_rounded, color: Pal.mute),
          const SizedBox(width: Sp.md),
          Expanded(child: Text(lock, style: Ty.body)),
        ]),
      );
    }

    final winning = AuctionRules.isWinning(s);
    final amount = int.tryParse(_amount.text.trim());
    final problem = AuctionRules.bidProblem(s, amount: amount, appId: _appId);
    final chips = AuctionRules.quickBids(s);
    return AuctionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle(Icons.gavel_rounded, 'Your bid',
            trailing: s.hasBid
                ? DsPill(winning ? 'Winning #${s.myBidRank}' : 'Rank #${s.myBidRank}',
                    tone: winning ? Pal.success : Pal.warning,
                    icon: winning ? Icons.emoji_events_rounded : Icons.trending_up_rounded)
                : null),
        const SizedBox(height: Sp.md),
        if (s.hasBid) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Sp.md),
            decoration: BoxDecoration(color: Pal.field, borderRadius: Rd.field),
            child: Text(
              'Current bid: ${s.myBidAmount} points for ${_appName(s.myBidAppId)}. '
              '${winning ? 'You hold a winning place.' : 'The top ${s.slots} ${s.slots == 1 ? 'bid wins' : 'bids win'}.'}',
              style: Ty.small.copyWith(color: Pal.ink),
            ),
          ),
          const SizedBox(height: Sp.md),
        ],
        _appPicker(s),
        const SizedBox(height: Sp.md),
        TextField(
          controller: _amount,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          scrollPadding: const EdgeInsets.only(bottom: 160),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
          style: Ty.headline,
          onChanged: (_) => setState(() {
            _okNote = '';
            _failNote = '';
          }),
          onSubmitted: (_) => _bid(),
          decoration: InputDecoration(
            labelText: s.hasBid ? 'New bid (points)' : 'Points to bid',
            suffixText: 'pts',
            errorText: problem,
            errorMaxLines: 3,
            helperText: 'You have ${s.balance} points. They are only spent if you win.',
            helperMaxLines: 2,
            border: OutlineInputBorder(borderRadius: Rd.field),
          ),
        ),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: Sp.sm),
          Wrap(spacing: Sp.sm, runSpacing: Sp.xs, children: [
            for (final q in chips)
              ChoiceChip(
                label: Text('${q.label}  ${q.amount}'),
                selected: amount == q.amount,
                onSelected: _busy
                    ? null
                    : (_) {
                        PerfSettings.tick();
                        _setAmount(q.amount);
                      },
              ),
          ]),
        ],
        if (_okNote.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          InfoNote(live: true, icon: Icons.check_circle_rounded, tone: Pal.success, text: _okNote),
        ],
        if (_failNote.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          InfoNote(live: true, icon: Icons.error_outline_rounded, tone: Pal.danger, text: _failNote),
        ],
        const SizedBox(height: Sp.md),
        FilledButton.icon(
          onPressed: (_busy || problem != null) ? null : _bid,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
              : const Icon(Icons.gavel_rounded),
          label: Text(_busy
              ? 'Placing bid...'
              : s.hasBid
                  ? 'Raise my bid'
                  : 'Place bid'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(Hit.min)),
        ),
      ]),
    );
  }
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.xs + 2),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Icon(Icons.circle, size: 5, color: Pal.mute),
        ),
        const SizedBox(width: Sp.sm),
        Expanded(child: Text(text, style: Ty.small)),
      ]),
    );
  }
}
