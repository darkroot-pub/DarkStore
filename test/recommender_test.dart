import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/core/recommend/recommender.dart';
import 'package:darkroot/data/models/app_model.dart';
import 'package:darkroot/data/models/recommend_config.dart';
import 'package:darkroot/data/models/share_config.dart';

AppModel app(String id, String cat, {String dev = 'dev', double rating = 4, bool pop = false, bool feat = false, String name = ''}) =>
    AppModel(
      id: id,
      name: name.isEmpty ? 'App $id' : name,
      packageName: 'pkg.$id',
      category: cat,
      developer: dev,
      rating: rating,
      isApproved: true,
      isPopular: pop,
      isFeatured: feat,
    );

void main() {
  final all = [
    app('g1', 'Games', name: 'Space racing game'),
    app('g2', 'Games', name: 'Racing cars'),
    app('g3', 'Games', name: 'Puzzle blocks'),
    app('t1', 'Tools', name: 'File manager'),
    app('t2', 'Tools', name: 'Flashlight', pop: true),
    app('m1', 'Music', name: 'Music player', feat: true),
  ];
  const cfg = RecommendConfig(explore: 0, maxItems: 5);
  final now = DateTime(2026, 11, 15);

  test('new person: no history still gives suggestions', () {
    final r = Recommender.forYou(all, const Signals(), cfg, uid: 'u', now: now);
    expect(r, isNotEmpty);
  });

  test('taste: a person who saved games gets games first', () {
    final r = Recommender.forYou(all, const Signals(savedIds: ['g1']), cfg, uid: 'u', now: now);
    expect(r.first.app.category, 'Games');
    expect(r.any((s) => s.app.id == 'g1'), isFalse, reason: 'an app already saved is not suggested again');
  });

  test('installed apps are hidden', () {
    final r = Recommender.forYou(all, const Signals(installedPackages: {'pkg.g1'}), cfg, uid: 'u', now: now);
    expect(r.any((s) => s.app.id == 'g1'), isFalse);
  });

  test('blocked apps never appear, pinned apps come first', () {
    final c = RecommendConfig(explore: 0, maxItems: 5, blocked: {'g2'}, pinned: ['t1']);
    final r = Recommender.forYou(all, const Signals(), c, uid: 'u', now: now);
    expect(r.any((s) => s.app.id == 'g2'), isFalse);
    expect(r.first.app.id, 't1');
  });

  test('similar apps share a category and exclude the seed', () {
    final r = Recommender.similarTo(all.first, all, const Signals(), cfg, now: now);
    expect(r.every((s) => s.app.id != 'g1'), isTrue);
    expect(r.first.app.category, 'Games');
  });

  test('category cap keeps a row varied', () {
    final c = RecommendConfig(explore: 0, maxItems: 3, maxPerCategory: 1);
    final r = Recommender.forYou(all, const Signals(), c, uid: 'u', now: now);
    expect(r.map((s) => s.app.category).toSet().length, r.length);
  });

  test('config parsing: bad values fall back, ids accept text or list', () {
    final c = RecommendConfig.fromMap({'maxItems': 'abc', 'explore': 500, 'pinned': 'a, b\nc', 'blocked': ['x']});
    expect(c.maxItems, 10);
    expect(c.explore, 100);
    expect(c.pinned, ['a', 'b', 'c']);
    expect(c.blocked, {'x'});
  });

  test('share text always carries the link', () {
    final t = const ShareConfig(appTemplate: 'Try {app}!').appText('Foo', 'foo1');
    expect(t.startsWith('Try Foo!'), isTrue);
    expect(t.contains('app.html?id=foo1'), isTrue);
  });
}
