import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/ads_service.dart';
import '../../../core/services/notifier_api.dart';
import 'auction_models.dart';
import 'auction_progress.dart';

/// The whole auction page in one server call (settings, round, my points, leaderboard, my banners).
final auctionStateProvider = FutureProvider.autoDispose<AuctionState>((ref) async {
  final progress = AuctionLoadProgress.instance..begin();
  final r = await NotifierApi.instance.post('/auction/state', {}, onStage: progress.stage);
  final s = AuctionState.fromMap(r);
  if (s.ok) unawaited(AuctionCache.save(r)); // the next visit opens from this copy at once
  progress.finish();
  return s;
});

enum AdStatus { granted, pending, skipped, failed }

class AdResult {
  final AdStatus status;
  final String message;
  final int points;
  const AdResult(this.status, this.message, {this.points = 0});
}

/// One rewarded ad -> auction points. Same safety as the app unlock ads: the points come from the SERVER
/// (Unity's signed callback), the app only shows the ad and asks what happened.
class AuctionService {
  AuctionService._();
  static final instance = AuctionService._();
  static const _kPending = 'auction_pending_tx';

  Future<AdResult> watchAd() async {
    try {
      final r = await NotifierApi.instance.post('/auction/ad/start', {});
      if (r['ok'] != true) return AdResult(AdStatus.failed, '${r['message'] ?? 'Could not start the ad.'}');
      final tx = '${r['txId']}';
      final ok = await AdsService.instance.ensureInit(
        gameId: '${r['gameId']}',
        placementId: '${r['placementId']}',
        testMode: r['testMode'] == true,
      );
      if (!ok) return AdResult(AdStatus.failed, 'Ads could not start. ${AdsService.instance.lastError}');
      if (!await AdsService.instance.waitReady()) {
        final why = AdsService.instance.lastError;
        return AdResult(AdStatus.failed, 'No ad is available right now. Try again in a moment.${why.isEmpty ? '' : '\n$why'}');
      }
      final out = await AdsService.instance.show(
        serverId: tx,
        onShown: () => unawaited(NotifierApi.instance.post('/auction/ad/event', {'txId': tx, 'event': 'shown'})),
      );
      if (out != AdOutcome.completed) {
        unawaited(NotifierApi.instance
            .post('/auction/ad/event', {'txId': tx, 'event': out == AdOutcome.skipped ? 'skipped' : 'failed'}));
        return AdResult(
            out == AdOutcome.skipped ? AdStatus.skipped : AdStatus.failed,
            out == AdOutcome.skipped
                ? 'The ad was closed before it finished, so no points were added. Watch the whole ad.'
                : 'The ad could not be shown. No points were used.');
      }
      await _remember(tx);
      await NotifierApi.instance.post('/auction/ad/event', {'txId': tx, 'event': 'completed'});
      return await _claim(tx, tries: 8);
    } catch (_) {
      return const AdResult(AdStatus.failed, 'Something went wrong. Please try again.');
    }
  }

  /// An ad finished earlier but the answer never arrived (app closed, offline...): ask again, never re-show an ad.
  Future<AdResult?> resumePending() async {
    final tx = (await SharedPreferences.getInstance()).getString(_kPending) ?? '';
    if (tx.isEmpty) return null;
    return _claim(tx, tries: 2);
  }

  Future<AdResult> _claim(String tx, {required int tries}) async {
    for (var i = 0; i < tries; i++) {
      final r = await NotifierApi.instance.post('/auction/ad/claim', {'txId': tx});
      final st = '${r['status'] ?? ''}';
      if (r['ok'] == true && st == 'granted') {
        await _remember(null);
        final p = (r['points'] is num) ? (r['points'] as num).toInt() : 0;
        return AdResult(AdStatus.granted, '+$p points added.', points: p);
      }
      if (st == 'expired' || r['code'] == 'not_found') {
        await _remember(null);
        return const AdResult(AdStatus.failed, 'That ad could not be confirmed. No points were added.');
      }
      await Future.delayed(Duration(milliseconds: 1200 + i * 500));
    }
    return const AdResult(AdStatus.pending,
        'The ad is being confirmed. Your points will appear in a moment: pull down to refresh.');
  }

  Future<void> _remember(String? tx) async {
    final p = await SharedPreferences.getInstance();
    if (tx == null) {
      await p.remove(_kPending);
    } else {
      await p.setString(_kPending, tx);
    }
  }
}
