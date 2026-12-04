import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/features/auction/data/auction_models.dart';
import 'package:darkroot/features/auction/data/auction_progress.dart';

void main() {
  group('AuctionLoadProgress (real steps)', () {
    final p = AuctionLoadProgress.instance;

    test('percent follows the finished steps, in order', () {
      p.begin();
      expect(p.percent, 0);
      p.stage('connect');
      expect(p.percent, 15);
      p.stage('auth');
      expect(p.percent, 30);
      p.stage('read');
      expect(p.percent, 85);
      p.finish();
      expect(p.percent, 100);
    });

    test('a step never goes backwards and unknown names are ignored', () {
      p.begin();
      p.stage('auth');
      p.stage('connect'); // late / repeated: ignored
      expect(p.percent, 30);
      p.stage('nonsense');
      expect(p.percent, 30);
    });

    test('begin() starts over (Try again)', () {
      p.stage('read');
      p.begin();
      expect(p.value, LoadStep.starting);
    });
  });

  group('saved copy', () {
    final map = <String, dynamic>{
      'ok': true,
      'enabled': true,
      'config': <String, dynamic>{},
      'me': <String, dynamic>{'loggedIn': true, 'balance': 40},
      'round': <String, dynamic>{'id': 3, 'secondsLeft': 600, 'minAds': 5, 'slots': 1},
    };

    test('the countdown is shortened by the age of the copy', () {
      final s = AuctionState.fromMap(map, age: const Duration(seconds: 120), savedAt: DateTime.now());
      expect(s.secondsLeft, 480);
      expect(s.fromCache, isTrue);
    });

    test('a copy older than the round is never negative', () {
      final s = AuctionState.fromMap(map, age: const Duration(hours: 5), savedAt: DateTime.now());
      expect(s.secondsLeft, 0);
    });

    test('a fresh answer is not marked as a copy', () {
      expect(AuctionState.fromMap(map).fromCache, isFalse);
    });
  });

  test('agoText', () {
    expect(agoText(DateTime.now().subtract(const Duration(seconds: 10))), 'just now');
    expect(agoText(DateTime.now().subtract(const Duration(minutes: 5))), '5 min ago');
    expect(agoText(DateTime.now().subtract(const Duration(hours: 3))), '3 h ago');
  });
}
