import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/features/auction/data/auction_logic.dart';
import 'package:darkroot/features/auction/data/auction_models.dart';

/// An auction page state as the server would send it.
AuctionState st({
  int slots = 1,
  int balance = 100,
  int adsWatched = 5,
  bool canBid = true,
  int myAmount = 0,
  int myRank = 0,
  String myApp = 'a1',
  List<Map<String, dynamic>> board = const [],
  List<Map<String, dynamic>> myApps = const [
    {'id': 'a1', 'name': 'Mine', 'logo': ''}
  ],
  int minBid = 50,
  int step = 10,
  bool enabled = true,
  bool loggedIn = true,
  bool round = true,
}) =>
    AuctionState.fromMap({
      'ok': true,
      'enabled': enabled,
      'config': {'minBid': minBid, 'bidStep': step, 'slots': slots, 'pointsPerAd': 10, 'minAds': 5},
      'me': {'loggedIn': loggedIn, 'balance': balance, 'adsWatched': adsWatched, 'canBid': canBid},
      'round': round ? {'id': 1, 'secondsLeft': 600, 'minAds': 5, 'slots': slots} : null,
      'myBid': myAmount > 0 ? {'appId': myApp, 'amount': myAmount, 'rank': myRank} : null,
      'board': board,
      'myApps': myApps,
    });

Map<String, dynamic> row(int rank, int amount, {bool mine = false}) =>
    {'rank': rank, 'amount': amount, 'devName': 'D$rank', 'appName': 'App$rank', 'appLogo': '', 'mine': mine};

void main() {
  test('phase: where the person stands', () {
    expect(AuctionRules.phase(st(enabled: false)), AuctionPhase.closed);
    expect(AuctionRules.phase(st(loggedIn: false)), AuctionPhase.signedOut);
    expect(AuctionRules.phase(st(round: false)), AuctionPhase.noRound);
    expect(AuctionRules.phase(st(myApps: const [])), AuctionPhase.noApps);
    expect(AuctionRules.phase(st(adsWatched: 2, canBid: false)), AuctionPhase.needAds);
    expect(AuctionRules.phase(st()), AuctionPhase.canBid);
    expect(AuctionRules.phase(st(myAmount: 60, myRank: 1)), AuctionPhase.winning);
    expect(AuctionRules.phase(st(myAmount: 60, myRank: 2)), AuctionPhase.outbid);
    expect(AuctionRules.phase(st(slots: 2, myAmount: 60, myRank: 2)), AuctionPhase.winning);
  });

  test('bidToLead: one point more than the bid that holds the last winning place', () {
    expect(AuctionRules.bidToLead(st()), 50, reason: 'empty board: the minimum bid');
    expect(AuctionRules.bidToLead(st(board: [row(1, 100), row(2, 80)])), 101);
    expect(AuctionRules.bidToLead(st(slots: 2, board: [row(1, 100), row(2, 80)])), 81);
    expect(AuctionRules.bidToLead(st(slots: 3, board: [row(1, 100), row(2, 80)])), 50, reason: 'a free place: the minimum');
    expect(AuctionRules.bidToLead(st(board: [row(1, 51)])), 52);
    // already bidding: never below the current bid plus the step, and my own row is not a rival
    expect(AuctionRules.bidToLead(st(myAmount: 60, myRank: 2, board: [row(1, 100), row(2, 60, mine: true)])), 101);
    expect(AuctionRules.bidToLead(st(myAmount: 100, myRank: 1, board: [row(1, 100, mine: true), row(2, 90)])), 110);
  });

  test('bidProblem: the same verdicts as the server', () {
    String? p(AuctionState s, int? amount, [String? app = 'a1']) => AuctionRules.bidProblem(s, amount: amount, appId: app);
    expect(p(st(), 50), isNull);
    expect(p(st(), null), isNotNull);
    expect(p(st(), 0), isNotNull);
    expect(p(st(), 50, null), isNotNull);
    expect(p(st(), 49), contains('minimum'));
    expect(p(st(balance: 40), 50), contains('You have 40'));
    expect(p(st(), 101), contains('You have 100'));
    final has = st(myAmount: 60, myRank: 2);
    expect(p(has, 50), contains('never lowered'));
    expect(p(has, 60), contains('already your bid'));
    expect(p(has, 65), contains('at least 10'));
    expect(p(has, 70), isNull);
    expect(p(has, 60, 'a2'), isNull, reason: 'same amount for another app is a valid switch');
  });

  test('quickBids: only amounts the person can afford, no duplicates', () {
    final rich = st(balance: 200, board: [row(1, 100)]);
    expect([for (final q in AuctionRules.quickBids(rich)) q.amount], [50, 101, 111, 200]);
    expect(AuctionRules.quickBids(rich).first.label, 'Minimum');
    expect([for (final q in AuctionRules.quickBids(st(balance: 60, board: [row(1, 100)]))) q.amount], [50, 60]);
    expect(AuctionRules.quickBids(st(balance: 20)), isEmpty);
    final raise = st(balance: 200, myAmount: 60, myRank: 2, board: [row(1, 100), row(2, 60, mine: true)]);
    expect([for (final q in AuctionRules.quickBids(raise)) q.amount], [70, 101, 111, 200]);
    expect(AuctionRules.quickBids(raise).first.label, 'Raise');
    final winning = st(balance: 200, myAmount: 60, myRank: 1, board: [row(1, 60, mine: true)]);
    expect([for (final q in AuctionRules.quickBids(winning)) q.amount], [70, 200]);
  });

  test('shortBy and adsFor', () {
    expect(AuctionRules.shortBy(st(balance: 40), 100), 60);
    expect(AuctionRules.shortBy(st(balance: 140), 100), 0);
    expect(AuctionRules.adsFor(60, 10), 6);
    expect(AuctionRules.adsFor(61, 10), 7);
    expect(AuctionRules.adsFor(0, 10), 0);
    expect(AuctionRules.adsFor(30, 0), 0);
  });

  test('deadlines', () {
    final now = DateTime.utc(2026, 1, 1, 12);
    expect(AuctionRules.deadlineOf('2026-01-03T12:00:00Z', now)!.text, 'in 2 days');
    expect(AuctionRules.deadlineOf('2026-01-01T17:00:00Z', now)!.text, 'in 5 h');
    expect(AuctionRules.deadlineOf('2026-01-01T12:40:00Z', now)!.text, 'in 40 min');
    expect(AuctionRules.deadlineOf('2026-01-01T23:59:59Z', now)!.urgent, isTrue);
    expect(AuctionRules.deadlineOf('2026-01-02T12:00:00Z', now)!.urgent, isFalse);
    final gone = AuctionRules.deadlineOf('2026-01-01T11:00:00Z', now)!;
    expect(gone.passed, isTrue);
    expect(gone.text, 'now');
    expect(AuctionRules.deadlineOf('', now), isNull);
    expect(AuctionRules.deadlineOf('not a date', now), isNull);
  });

  test('leftText stays available from the logic file', () {
    expect(leftText(0), 'ended');
    expect(leftText(125), '2m 05s');
  });
}
