/// Server answer of POST /auction/state, parsed defensively (a missing or odd field never crashes the page).
int _i(Object? v, [int d = 0]) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? d;
String _s(Object? v) => v == null ? '' : '$v';
List<Map<String, dynamic>> _list(Object? v) => v is List
    ? [for (final x in v) if (x is Map) Map<String, dynamic>.from(x)]
    : const [];

class AuctionStep {
  final String title, body, image;
  const AuctionStep(this.title, this.body, this.image);
}

class AuctionDemo {
  final String url, caption;
  const AuctionDemo(this.url, this.caption);
}

/// Texts and numbers the admin controls (admin app > Auction).
class AuctionConfig {
  final String title, intro, bannerSize, rules, winnerNote;
  final int minAds, pointsPerAd, minBid, bidStep, roundDays, showDays, slots, maxAdsPerDay, submitHours;
  final bool showHall;
  final List<AuctionStep> steps;
  final List<AuctionDemo> demos;
  const AuctionConfig({
    this.title = 'Banner auction',
    this.intro = '',
    this.bannerSize = '',
    this.rules = '',
    this.winnerNote = '',
    this.minAds = 5,
    this.pointsPerAd = 10,
    this.minBid = 50,
    this.bidStep = 10,
    this.roundDays = 7,
    this.showDays = 7,
    this.slots = 1,
    this.maxAdsPerDay = 30,
    this.submitHours = 48,
    this.showHall = true,
    this.steps = const [],
    this.demos = const [],
  });

  factory AuctionConfig.fromMap(Map<String, dynamic> m) => AuctionConfig(
        title: _s(m['title']).isEmpty ? 'Banner auction' : _s(m['title']),
        intro: _s(m['intro']),
        bannerSize: _s(m['bannerSize']),
        rules: _s(m['rules']),
        winnerNote: _s(m['winnerNote']),
        minAds: _i(m['minAds'], 5),
        pointsPerAd: _i(m['pointsPerAd'], 10),
        minBid: _i(m['minBid'], 50),
        bidStep: _i(m['bidStep'], 10),
        roundDays: _i(m['roundDays'], 7),
        showDays: _i(m['showDays'], 7),
        slots: _i(m['slots'], 1),
        maxAdsPerDay: _i(m['maxAdsPerDay'], 30),
        submitHours: _i(m['submitHours'], 48),
        showHall: m['showHall'] != false,
        steps: [
          for (final x in _list(m['steps']))
            AuctionStep(_s(x['title']), _s(x['body']), _s(x['image']))
        ],
        demos: [
          for (final x in _list(m['demoImages']))
            if (_s(x['url']).isNotEmpty) AuctionDemo(_s(x['url']), _s(x['caption']))
        ],
      );
}

class BoardRow {
  final int rank, amount;
  final String devName, appName, appLogo;
  final bool mine;
  const BoardRow(this.rank, this.amount, this.devName, this.appName, this.appLogo, this.mine);
}

class MyApp {
  final String id, name, logo;
  const MyApp(this.id, this.name, this.logo);
}

class MyBanner {
  final int id;
  final String status, appName, imageUrl, title, subtitle, buttonText, adminNote, submitBy, liveUntil;
  final int amount;
  const MyBanner({
    required this.id,
    required this.status,
    this.appName = '',
    this.imageUrl = '',
    this.title = '',
    this.subtitle = '',
    this.buttonText = '',
    this.adminNote = '',
    this.submitBy = '',
    this.liveUntil = '',
    this.amount = 0,
  });
}

class HallRow {
  final String devName, appName;
  final int amount;
  const HallRow(this.devName, this.appName, this.amount);
}

class AuctionState {
  final bool ok, enabled, loggedIn;
  final String message;
  final AuctionConfig config;
  final int roundId, secondsLeft, minAds, slots;
  final bool hasRound;
  final int balance, adsWatched, adsToday;
  final bool canBid;
  final int myBidAmount, myBidRank;
  final String myBidAppId;
  final List<BoardRow> board;
  final List<MyApp> myApps;
  final List<MyBanner> myBanners;
  final List<HallRow> hall;
  final DateTime fetchedAt;

  /// True when this is the copy saved on the phone (shown at once while the fresh answer loads).
  final bool fromCache;
  final DateTime? savedAt;

  const AuctionState({
    required this.ok,
    this.enabled = true,
    this.loggedIn = false,
    this.message = '',
    this.config = const AuctionConfig(),
    this.hasRound = false,
    this.roundId = 0,
    this.secondsLeft = 0,
    this.minAds = 5,
    this.slots = 1,
    this.balance = 0,
    this.adsWatched = 0,
    this.adsToday = 0,
    this.canBid = false,
    this.myBidAmount = 0,
    this.myBidRank = 0,
    this.myBidAppId = '',
    this.board = const [],
    this.myApps = const [],
    this.myBanners = const [],
    this.hall = const [],
    required this.fetchedAt,
    this.fromCache = false,
    this.savedAt,
  });

  bool get hasBid => myBidAmount > 0;
  int get adsLeft => (minAds - adsWatched).clamp(0, 9999);

  factory AuctionState.failed(String message) =>
      AuctionState(ok: false, message: message, fetchedAt: DateTime.now());

  /// [age] is how old the map is when it comes from the phone's saved copy: the countdown is shortened by it.
  factory AuctionState.fromMap(Map<String, dynamic> m, {Duration age = Duration.zero, DateTime? savedAt}) {
    if (m['ok'] != true) {
      return AuctionState.failed(_s(m['message']).isEmpty ? 'Could not load the auction.' : _s(m['message']));
    }
    final cfg = AuctionConfig.fromMap(m['config'] is Map ? Map<String, dynamic>.from(m['config'] as Map) : const {});
    final me = m['me'] is Map ? Map<String, dynamic>.from(m['me'] as Map) : const <String, dynamic>{};
    final r = m['round'] is Map ? Map<String, dynamic>.from(m['round'] as Map) : null;
    final bid = m['myBid'] is Map ? Map<String, dynamic>.from(m['myBid'] as Map) : null;
    return AuctionState(
      ok: true,
      enabled: m['enabled'] != false,
      loggedIn: me['loggedIn'] == true,
      config: cfg,
      hasRound: r != null,
      roundId: _i(r?['id']),
      secondsLeft: (_i(r?['secondsLeft']) - age.inSeconds).clamp(0, 1 << 30),
      minAds: r == null ? cfg.minAds : _i(r['minAds'], cfg.minAds),
      slots: r == null ? cfg.slots : _i(r['slots'], cfg.slots),
      balance: _i(me['balance']),
      adsWatched: _i(me['adsWatched']),
      adsToday: _i(me['adsToday']),
      canBid: me['canBid'] == true,
      myBidAmount: _i(bid?['amount']),
      myBidRank: _i(bid?['rank']),
      myBidAppId: _s(bid?['appId']),
      board: [
        for (final x in _list(m['board']))
          BoardRow(_i(x['rank']), _i(x['amount']), _s(x['devName']), _s(x['appName']), _s(x['appLogo']), x['mine'] == true)
      ],
      myApps: [for (final x in _list(m['myApps'])) MyApp(_s(x['id']), _s(x['name']), _s(x['logo']))],
      myBanners: [
        for (final x in _list(m['myBanners']))
          MyBanner(
            id: _i(x['id']),
            status: _s(x['status']),
            appName: _s(x['app_name']),
            imageUrl: _s(x['image_url']),
            title: _s(x['title']),
            subtitle: _s(x['subtitle']),
            buttonText: _s(x['button_text']),
            adminNote: _s(x['admin_note']),
            submitBy: _s(x['submit_by']),
            liveUntil: _s(x['live_until']),
            amount: _i(x['amount']),
          )
      ],
      hall: [for (final x in _list(m['hall'])) HallRow(_s(x['dev_name']), _s(x['app_name']), _i(x['amount']))],
      fetchedAt: DateTime.now(),
      fromCache: savedAt != null,
      savedAt: savedAt,
    );
  }
}
