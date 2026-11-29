import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../data/auction_models.dart';
import '../../data/auction_service.dart';
import '../widgets/auction_banner_card.dart';
import '../widgets/auction_parts.dart';

/// Banner auction: watch ads -> earn points -> bid -> the highest bid wins the Home banner.
/// Texts, steps and demo pictures are written by the admin (admin app > Auction), so the page explains itself.
class AuctionScreen extends ConsumerStatefulWidget {
  const AuctionScreen({super.key});

  @override
  ConsumerState<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends ConsumerState<AuctionScreen> {
  bool _watching = false;

  @override
  void initState() {
    super.initState();
    // An ad that was finished earlier but not confirmed yet (app closed, offline): ask again, never re-show.
    unawaited(AuctionService.instance.resumePending().then((r) {
      if (r != null && r.status == AdStatus.granted && mounted) {
        ref.invalidate(auctionStateProvider);
      }
    }));
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 4)));
  }

  Future<void> _watch() async {
    if (_watching) return;
    setState(() => _watching = true);
    final r = await AuctionService.instance.watchAd();
    if (!mounted) return;
    setState(() => _watching = false);
    _toast(r.message);
    ref.invalidate(auctionStateProvider);
  }

  Future<void> _refresh() async {
    ref.invalidate(auctionStateProvider);
    try {
      await ref.read(auctionStateProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(auctionStateProvider);
    final title = st.valueOrNull?.config.title ?? 'Banner auction';
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/apps'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.ink, fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _refresh,
                  icon: Icon(Icons.refresh_rounded, color: Pal.sub),
                ),
              ]),
            ),
            Expanded(
              child: st.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => RetryBox(message: 'Could not load the auction.', onRetry: _refresh),
                data: (s) => s.ok
                    ? RefreshIndicator(onRefresh: _refresh, child: _content(s))
                    : RetryBox(message: s.message, onRetry: _refresh),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _content(AuctionState s) {
    if (!s.enabled) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        IntroCard(config: s.config),
        const SizedBox(height: 12),
        const InfoCard(
            icon: Icons.pause_circle_outline_rounded,
            text: 'The banner auction is closed right now. Please check back later.'),
      ]);
    }
    final actionable = [for (final b in s.myBanners) if (b.status == 'awaiting' || b.status == 'rejected' || b.status == 'pending' || b.status == 'approved') b];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        for (final b in actionable.take(2)) ...[
          AuctionBannerCard(
            key: ValueKey('banner${b.id}'),
            banner: b,
            config: s.config,
            onChanged: () => ref.invalidate(auctionStateProvider),
          ),
          const SizedBox(height: 12),
        ],
        IntroCard(config: s.config),
        const SizedBox(height: 12),
        RoundCard(state: s),
        const SizedBox(height: 12),
        PointsCard(state: s, watching: _watching, onWatch: _watch),
        const SizedBox(height: 12),
        BidCard(state: s, onChanged: () => ref.invalidate(auctionStateProvider), onToast: _toast),
        const SizedBox(height: 12),
        BoardCard(state: s),
        const SizedBox(height: 12),
        HowItWorks(config: s.config),
        if (s.config.showHall && s.hall.isNotEmpty) ...[
          const SizedBox(height: 12),
          HallCard(rows: s.hall),
        ],
      ],
    );
  }
}
