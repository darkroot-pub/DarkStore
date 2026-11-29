import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/features/auction/data/auction_models.dart';
import 'package:darkroot/features/auction/presentation/widgets/auction_parts.dart';

void main() {
  test('server answer is parsed, with defaults for anything missing', () {
    final s = AuctionState.fromMap({
      'ok': true,
      'enabled': true,
      'config': {
        'title': 'Banner auction',
        'minAds': 5,
        'pointsPerAd': 10,
        'steps': [
          {'title': 'Watch', 'body': 'ads', 'image': 'https://x.test/a.png'}
        ],
        'demoImages': [
          {'url': 'https://x.test/d.png', 'caption': 'Home'},
          {'url': '', 'caption': 'dropped'}
        ],
      },
      'me': {'balance': 70, 'adsWatched': 5, 'canBid': true, 'loggedIn': true, 'adsToday': 5},
      'round': {'id': 3, 'secondsLeft': 3600, 'minAds': 5, 'slots': 1},
      'myBid': {'appId': 'app_1', 'amount': 60, 'rank': 2},
      'board': [
        {'rank': 1, 'amount': 90, 'devName': 'A', 'appName': 'AA', 'appLogo': '', 'mine': false},
        {'rank': 2, 'amount': 60, 'devName': 'B', 'appName': 'BB', 'appLogo': '', 'mine': true},
      ],
      'myApps': [
        {'id': 'app_1', 'name': 'BB', 'logo': ''}
      ],
      'myBanners': [
        {'id': 7, 'status': 'awaiting', 'amount': 60, 'app_name': 'BB'}
      ],
    });
    expect(s.ok && s.enabled && s.loggedIn && s.hasRound, isTrue);
    expect(s.balance, 70);
    expect(s.canBid, isTrue);
    expect(s.hasBid, isTrue);
    expect(s.myBidRank, 2);
    expect(s.board.length, 2);
    expect(s.board[1].mine, isTrue);
    expect(s.config.steps.single.image, 'https://x.test/a.png');
    expect(s.config.demos.length, 1, reason: 'a demo without a link is dropped');
    expect(s.myBanners.single.status, 'awaiting');
    expect(s.adsLeft, 0);
  });

  test('a failed or odd answer never throws', () {
    expect(AuctionState.fromMap({'ok': false, 'message': 'x'}).ok, isFalse);
    expect(AuctionState.fromMap({'ok': true}).hasRound, isFalse);
    final s = AuctionState.fromMap({'ok': true, 'board': 'oops', 'me': 5, 'config': null});
    expect(s.board, isEmpty);
    expect(s.config.minAds, 5);
  });

  test('countdown text', () {
    expect(leftText(0), 'ended');
    expect(leftText(45), '45s');
    expect(leftText(125), '2m 05s');
    expect(leftText(3 * 3600 + 12 * 60), '3h 12m');
    expect(leftText(6 * 86400 + 4 * 3600), '6d 04h');
  });
}
