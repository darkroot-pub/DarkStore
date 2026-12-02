import 'package:darkroot/core/state/wishlist_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer c;
  WishlistNotifier n() => c.read(wishlistProvider.notifier);
  List<String> ids() => c.read(wishlistProvider);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    c = ProviderContainer();
    c.read(wishlistProvider); // builds it
    await Future<void>.delayed(Duration.zero);
  });
  tearDown(() => c.dispose());

  test('newest first, no duplicates, toggling removes', () async {
    expect(await n().toggle('a', premium: false), WishlistResult.added);
    expect(await n().toggle('b', premium: false), WishlistResult.added);
    expect(ids(), ['b', 'a']);
    expect(await n().toggle('a', premium: false), WishlistResult.removed);
    expect(ids(), ['b']);
  });

  test('free members stop at the limit, premium does not', () async {
    for (var i = 0; i < kFreeWishlistLimit; i++) {
      expect(await n().toggle('app$i', premium: false), WishlistResult.added);
    }
    expect(await n().toggle('extra', premium: false), WishlistResult.limitReached);
    expect(ids().length, kFreeWishlistLimit);
    expect(await n().toggle('extra', premium: true), WishlistResult.added);
    expect(ids().first, 'extra');
  });

  test('remove returns the old place and restore puts it back there', () async {
    for (final id in ['c', 'b', 'a']) {
      await n().toggle(id, premium: true);
    }
    expect(ids(), ['a', 'b', 'c']);
    final at = await n().remove('b');
    expect(at, 1);
    expect(ids(), ['a', 'c']);
    await n().restore('b', at);
    expect(ids(), ['a', 'b', 'c']);
    await n().restore('b', 0); // already there: nothing changes
    expect(ids(), ['a', 'b', 'c']);
    expect(await n().remove('zzz'), -1);
  });

  test('removeAll takes several at once and Undo of "clear all" restores the order', () async {
    for (final id in ['d', 'c', 'b', 'a']) {
      await n().toggle(id, premium: true);
    }
    await n().removeAll(['b', 'c']);
    expect(ids(), ['a', 'd']);
    final before = ['a', 'b', 'c', 'd'];
    await n().removeAll(ids());
    expect(ids(), isEmpty);
    for (var i = 0; i < before.length; i++) {
      await n().restore(before[i], i);
    }
    expect(ids(), before);
  });

  test('the list survives a restart', () async {
    await n().toggle('a', premium: true);
    await n().toggle('b', premium: true);
    final again = ProviderContainer();
    addTearDown(again.dispose);
    again.read(wishlistProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(again.read(wishlistProvider), ['b', 'a']);
  });
}
