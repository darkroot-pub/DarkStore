import 'package:flutter_test/flutter_test.dart';
import 'package:darkroot/core/search/search_engine.dart';
import 'package:darkroot/data/models/app_model.dart';
import 'package:darkroot/data/models/search_config.dart';

AppModel app(String id, String name, {String cat = 'Tools', String dev = 'dev', double rating = 4, bool ads = false, String pkg = ''}) =>
    AppModel(
      id: id,
      name: name,
      packageName: pkg.isEmpty ? 'pkg.$id' : pkg,
      category: cat,
      developer: dev,
      rating: rating,
      hasAds: ads,
      isApproved: true,
    );

void main() {
  final apps = [
    app('1', 'WhatsApp Messenger', cat: 'Social', dev: 'Meta'),
    app('2', 'File Manager', cat: 'Tools', rating: 4.5),
    app('3', 'Space Racing', cat: 'Games', ads: true, rating: 3),
    app('4', 'Racing Cars 3D', cat: 'Games', rating: 4.8),
    app('5', 'Photo Editor', cat: 'Photography'),
  ];
  const cfg = SearchConfig();

  List<String> names(List<SearchHit> h) => [for (final x in h) x.app.name];

  test('exact and prefix matches rank first', () {
    final r = SearchEngine.search(apps, 'racing', cfg);
    expect(names(r).toSet(), {'Space Racing', 'Racing Cars 3D'});
    expect(r.first.app.name, 'Racing Cars 3D'); // name starts with the word
  });

  test('every word must match (AND)', () {
    final r = SearchEngine.search(apps, 'space racing', cfg);
    expect(names(r), ['Space Racing']);
  });

  test('a small typo still finds the app', () {
    final r = SearchEngine.search(apps, 'whatsap', cfg);
    expect(names(r), contains('WhatsApp Messenger'));
    final off = SearchEngine.search(apps, 'whatsapp', const SearchConfig(fuzzy: false));
    expect(names(off), contains('WhatsApp Messenger'));
  });

  test('filters narrow the list', () {
    final r = SearchEngine.search(apps, 'racing', cfg, filters: const SearchFilters(noAds: true));
    expect(names(r), ['Racing Cars 3D']);
    final g = SearchEngine.search(apps, 'racing', cfg, filters: const SearchFilters(minRating: 4));
    expect(names(g), ['Racing Cars 3D']);
    final c = SearchEngine.search(apps, 'racing', cfg, filters: const SearchFilters(category: 'Tools'));
    expect(c, isEmpty);
  });

  test('hide installed removes installed packages', () {
    final r = SearchEngine.search(apps, 'racing', cfg,
        filters: const SearchFilters(hideInstalled: true), installed: {'pkg.4'});
    expect(names(r), ['Space Racing']);
  });

  test('duplicates by package are merged', () {
    final dup = [app('a', 'Notes', pkg: 'same.pkg'), app('b', 'Notes', pkg: 'same.pkg')];
    expect(SearchEngine.search(dup, 'notes', cfg).length, 1);
  });

  test('sort by name and rating', () {
    final byName = SearchEngine.search(apps, 'racing', cfg, sort: SearchSort.name);
    expect(names(byName), ['Racing Cars 3D', 'Space Racing']);
    final byRating = SearchEngine.search(apps, 'racing', cfg, sort: SearchSort.rating);
    expect(byRating.first.app.name, 'Racing Cars 3D');
  });

  test('empty and symbol-only queries give nothing', () {
    expect(SearchEngine.search(apps, '', cfg), isEmpty);
    expect(SearchEngine.search(apps, '  !! ', cfg), isEmpty);
  });

  test('did you mean offers close names', () {
    expect(SearchEngine.didYouMean('photo edtor', apps), contains('Photo Editor'));
  });

  test('edit distance', () {
    expect(SearchEngine.editDistance('abc', 'abc', 2), 0);
    expect(SearchEngine.editDistance('abc', 'abd', 2), 1);
    expect(SearchEngine.editDistance('ab', 'ba', 2), 1); // swapped letters
  });

  test('matched part of the name is reported for highlighting', () {
    final r = SearchEngine.search(apps, 'file', cfg);
    final m = r.first.marks;
    expect(m, isNotEmpty);
    expect(r.first.app.name.substring(m.first.$1, m.first.$2).toLowerCase(), 'file');
  });
}
