import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/state/perf_settings.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/auction_models.dart';
import '../../data/auction_progress.dart';
import '../../data/auction_service.dart';
import '../widgets/auction_about.dart';
import '../widgets/auction_banner_card.dart';
import '../widgets/auction_bid.dart';
import '../widgets/auction_board.dart';
import '../widgets/auction_hero.dart';
import '../widgets/auction_loading.dart';
import '../widgets/auction_parts.dart';

/// Banner auction: watch ads -> earn points -> bid -> the highest bid wins the Home banner.
///
/// Reading order, top to bottom: your banner (if you won) -> where you stand and the one thing to do next ->
/// earn points -> bid -> leaderboard -> recent winners -> how it works (open for newcomers, folded for regulars).
/// Texts, steps and demo pictures are written by the admin (admin app > Auction), so the page explains itself.
class AuctionScreen extends ConsumerStatefulWidget {
  const AuctionScreen({super.key});

  @override
  ConsumerState<AuctionScreen> createState() => _AuctionScreenState();
}

class _AuctionScreenState extends ConsumerState<AuctionScreen> with WidgetsBindingObserver {
  bool _watching = false;
  AdResult? _lastAd;
  DateTime? _pausedAt;
  final _bidKey = GlobalKey();

  /// The copy saved on the phone at the last visit: shown at once while the fresh answer loads.
  AuctionState? _saved;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(AuctionCache.read().then((c) {
      if (c != null && mounted) setState(() => _saved = c);
    }));
    // An ad that was finished earlier but not confirmed yet (app closed, offline): ask again, never re-show.
    unawaited(AuctionService.instance.resumePending().then((r) {
      if (r != null && r.status == AdStatus.granted && mounted) {
        setState(() => _lastAd = r);
        ref.invalidate(auctionStateProvider);
      }
    }));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back after a while (other app, locked phone): the leaderboard may have moved, so load it again.
  /// Not while an ad is playing: the ad flow refreshes the page itself.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      if (at != null && !_watching && DateTime.now().difference(at) > const Duration(seconds: 30)) {
        ref.invalidate(auctionStateProvider);
      }
    }
  }

  Future<void> _watch() async {
    if (_watching) return;
    PerfSettings.tick();
    setState(() {
      _watching = true;
      _lastAd = null;
    });
    final r = await AuctionService.instance.watchAd();
    if (!mounted) return;
    setState(() {
      _watching = false;
      _lastAd = r;
    });
    if (r.status == AdStatus.granted) PerfSettings.tick();
    ref.invalidate(auctionStateProvider);
  }

  Future<void> _refresh() async {
    ref.invalidate(auctionStateProvider);
    try {
      await ref.read(auctionStateProvider.future);
    } catch (_) {}
  }

  /// The countdown reached zero: load the result now, and once more shortly after (the server closes the round
  /// and opens the next one within a minute).
  void _onRoundEnded() {
    if (!mounted) return;
    ref.invalidate(auctionStateProvider);
    Future<void>.delayed(const Duration(seconds: 20), () {
      if (mounted) ref.invalidate(auctionStateProvider);
    });
  }

  void _goToBid() {
    final ctx = _bidKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, duration: Mo.slow, curve: Mo.out, alignment: .05);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(auctionStateProvider);
    final title = st.valueOrNull?.config.title ?? _saved?.config.title ?? 'Banner auction';
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, Sp.lg, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/apps'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.headline),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _refresh,
                  icon: Icon(Icons.refresh_rounded, color: Pal.sub),
                ),
              ]),
            ),
            Expanded(child: _body(st)),
          ]),
        ),
      ),
    );
  }

  /// Fresh answer when there is one; otherwise the saved copy (with a thin "updating" line or a "could not update"
  /// note); only when there is nothing to show yet, the loading screen with the real percentage.
  Widget _body(AsyncValue<AuctionState> st) {
    final fresh = st.valueOrNull;
    final freshOk = fresh != null && fresh.ok;
    final working = st.isLoading;
    if (freshOk) {
      return _page(fresh, updating: working);
    }
    final saved = _saved;
    if (working) {
      return saved != null
          ? _page(saved, updating: true)
          : AuctionLoading(onRetry: _refresh);
    }
    final why = _friendly(fresh != null ? fresh.message : null);
    if (saved != null) return _page(saved, failed: why);
    return _problem(why);
  }

  /// A short, plain reason (the raw network error text is never shown to the person).
  String _friendly(String? raw) {
    final m = (raw ?? '').toLowerCase();
    if (m.isEmpty || m.contains('exception') || m.contains('socket') || m.contains('host') || m.contains('timeout')) {
      return 'Please check your internet connection and try again.';
    }
    return raw!;
  }

  Widget _page(AuctionState s, {bool updating = false, String? failed}) {
    return Column(children: [
      if (updating)
        const LinearProgressIndicator(minHeight: 3)
      else
        const SizedBox(height: 3),
      Expanded(child: RefreshIndicator(onRefresh: _refresh, child: _content(s, failed: failed))),
    ]);
  }

  Widget _problem(String message) => DsEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load the auction',
        message: message,
        actionLabel: 'Try again',
        onAction: _refresh,
      );

  Widget _content(AuctionState s, {String? failed}) {
    const shown = {'awaiting', 'rejected', 'pending', 'approved'};
    final banners = [for (final b in s.myBanners) if (shown.contains(b.status)) b];
    final play = s.enabled && s.loggedIn && s.hasRound;
    final newcomer = s.adsWatched == 0 && !s.hasBid;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl),
      children: [
        if (s.fromCache && s.savedAt != null) ...[
          InfoNote(
            live: true,
            icon: failed == null ? Icons.update_rounded : Icons.cloud_off_rounded,
            tone: failed == null ? Pal.info : Pal.warning,
            text: failed == null
                ? 'Showing the page saved ${agoText(s.savedAt!)}. Updating now...'
                : 'Could not update. Showing the page saved ${agoText(s.savedAt!)}. $failed',
          ),
          const SizedBox(height: Sp.md),
        ],
        for (final b in banners.take(2)) ...[
          AuctionBannerCard(
            key: ValueKey('banner${b.id}'),
            banner: b,
            config: s.config,
            onChanged: () => ref.invalidate(auctionStateProvider),
          ),
          const SizedBox(height: Sp.md),
        ],
        HeroCard(state: s, onBid: _goToBid, onEnded: _onRoundEnded),
        if (play) ...[
          const SizedBox(height: Sp.md),
          EarnCard(state: s, watching: _watching, result: _lastAd, onWatch: _watch),
          const SizedBox(height: Sp.md),
          KeyedSubtree(
            key: _bidKey,
            child: BidCard(state: s, onChanged: () => ref.invalidate(auctionStateProvider)),
          ),
        ],
        if (s.enabled && s.hasRound) ...[
          const SizedBox(height: Sp.md),
          BoardCard(state: s),
        ],
        if (s.enabled && s.config.showHall && s.hall.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          HallCard(rows: s.hall),
        ],
        const SizedBox(height: Sp.md),
        AboutCard(key: const ValueKey('about'), config: s.config, initiallyExpanded: newcomer || !s.enabled),
      ],
    );
  }
}
