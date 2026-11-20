import 'dart:math' as math;

import '../../data/models/app_model.dart';
import '../../data/models/search_config.dart';

enum SearchSort { best, rating, newest, name }

/// Narrowing the results (the Filters sheet).
class SearchFilters {
  final double minRating; // 0 = any
  final String category; // '' = all
  final bool noAds;
  final bool hideInstalled;
  const SearchFilters({this.minRating = 0, this.category = '', this.noAds = false, this.hideInstalled = false});

  bool get isActive => count > 0;
  int get count => (minRating > 0 ? 1 : 0) + (category.isNotEmpty ? 1 : 0) + (noAds ? 1 : 0) + (hideInstalled ? 1 : 0);

  SearchFilters copyWith({double? minRating, String? category, bool? noAds, bool? hideInstalled}) => SearchFilters(
        minRating: minRating ?? this.minRating,
        category: category ?? this.category,
        noAds: noAds ?? this.noAds,
        hideInstalled: hideInstalled ?? this.hideInstalled,
      );
}

/// One result: the app, its score and which parts of the name matched (to draw in bold).
class SearchHit {
  final AppModel app;
  final double score;
  final List<(int, int)> marks; // [start, end) inside app.name
  const SearchHit(this.app, this.score, this.marks);
}

/// Everything the search screen needs after one off-isolate search.
class SearchResult {
  final List<SearchHit> hits;
  final List<String> suggestions; // "Did you mean …?" when there are no hits
  const SearchResult([this.hits = const [], this.suggestions = const []]);
}

class _Doc {
  final String name; // lower case
  final String nameNorm; // words joined by one space
  final List<String> nameWords;
  final String initials;
  final String pkg;
  final String dev;
  final List<String> devWords;
  final String cat;
  final String desc;
  const _Doc(this.name, this.nameNorm, this.nameWords, this.initials, this.pkg, this.dev, this.devWords, this.cat, this.desc);
}

/// Search with typo tolerance, word/prefix/initials matching, synonyms and field weights
/// (name > package > developer > category > description). Pure Dart, no Flutter.
///   * every word of the query must match somewhere (so "photo editor" narrows down)
///   * an exact name beats a name that starts with the word, which beats a word inside the name
///   * "whatsap" still finds WhatsApp (edit distance 1-2), "yt" can find "You Tube"
///   * the admin's synonym groups ("wa = whatsapp") are searched too
///   * quality (featured, popular, rating) only breaks ties between similar matches
class SearchEngine {
  SearchEngine._();

  static final _split = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
  static final _docs = <String, _Doc>{};

  static List<String> words(String s) => s.toLowerCase().split(_split).where((e) => e.isNotEmpty).toList();

  static _Doc _doc(AppModel a) {
    final key = '${a.id}|${a.name}|${a.developer}|${a.category}|${a.packageName}';
    final hit = _docs[key];
    if (hit != null) return hit;
    if (_docs.length > 8000) _docs.clear();
    final nw = words(a.name);
    final dev = (a.developer.isNotEmpty ? a.developer : a.submittedBy).toLowerCase();
    final desc = a.description.length > 300 ? a.description.substring(0, 300) : a.description;
    final d = _Doc(
      a.name.toLowerCase(),
      nw.join(' '),
      nw,
      nw.map((w) => w.substring(0, 1)).join(),
      a.packageName.toLowerCase(),
      dev,
      words(dev),
      a.category.toLowerCase(),
      desc.toLowerCase(),
    );
    _docs[key] = d;
    return d;
  }

  /// Edit distance (insert, delete, replace, swap two letters) that gives up above [maxDist].
  static int editDistance(String a, String b, int maxDist) {
    if ((a.length - b.length).abs() > maxDist) return maxDist + 1;
    if (a == b) return 0;
    final n = a.length, m = b.length;
    var prev2 = List<int>.filled(m + 1, 0);
    var prev = List<int>.generate(m + 1, (j) => j);
    var cur = List<int>.filled(m + 1, 0);
    for (var i = 1; i <= n; i++) {
      cur[0] = i;
      var rowMin = cur[0];
      for (var j = 1; j <= m; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var v = math.min(math.min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost);
        if (i > 1 && j > 1 && a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) && a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
          v = math.min(v, prev2[j - 2] + 1);
        }
        cur[j] = v;
        if (v < rowMin) rowMin = v;
      }
      if (rowMin > maxDist) return maxDist + 1;
      final t = prev2;
      prev2 = prev;
      prev = cur;
      cur = t;
    }
    return prev[m];
  }

  /// Other ways to write [token] (the admin's synonym groups), without [token] itself.
  static List<String> _alternatives(String token, List<List<String>> groups) {
    final out = <String>[];
    for (final g in groups) {
      if (g.contains(token)) {
        for (final w in g) {
          if (w != token && !out.contains(w)) out.add(w);
        }
      }
    }
    return out;
  }

  static double _tokenScore(String t, _Doc d, SearchConfig cfg) {
    var best = 0.0;
    if (t.contains(' ')) {
      // a multi-word synonym such as "whats app": match it as a phrase
      if (d.nameNorm.contains(t)) return 70;
      if (cfg.searchDescriptions && d.desc.contains(t)) return 10;
      return 0;
    }
    for (final w in d.nameWords) {
      if (w == t) {
        best = math.max(best, 100.0);
      } else if (w.startsWith(t)) {
        best = math.max(best, 80.0 - math.min(10.0, (w.length - t.length) * 0.5));
      }
    }
    if (best < 55 && d.name.contains(t)) best = 55;
    if (best < 60 && t.length >= 2 && d.nameWords.length >= 2 && d.initials.startsWith(t)) best = 60;
    if (best < 30 && d.pkg.contains(t)) best = 30;
    if (best < 28) {
      for (final w in d.devWords) {
        if (w == t) {
          best = math.max(best, 28.0);
        } else if (w.startsWith(t)) {
          best = math.max(best, 25.0);
        }
      }
    }
    if (best < 18 && d.dev.contains(t)) best = 18;
    if (best < 15 && d.cat.contains(t)) best = 15;
    if (best < 8 && cfg.searchDescriptions && d.desc.contains(t)) best = 8;
    if (best == 0 && cfg.fuzzy && t.length >= 4) {
      final maxD = t.length >= 8 ? 2 : 1;
      for (final w in d.nameWords) {
        final dist = editDistance(t, w, maxD);
        if (dist <= maxD) best = math.max(best, 45.0 - dist * 8.0);
      }
      if (best == 0) {
        for (final w in d.devWords) {
          if (editDistance(t, w, maxD) <= maxD) best = math.max(best, 18.0);
        }
      }
    }
    return best;
  }

  static int _sourceRank(AppModel a) => a.isFdroid ? 2 : (a.isOrion ? 1 : 0);

  /// Results for [query] in [apps], best first (or by [sort]). Duplicates by package name are
  /// merged, keeping the DarkStore copy before Open source before F-Droid.
  static List<SearchHit> search(
    Iterable<AppModel> apps,
    String query,
    SearchConfig cfg, {
    SearchFilters filters = const SearchFilters(),
    SearchSort sort = SearchSort.best,
    Set<String> installed = const {},
  }) {
    final toks = words(query).take(6).toList();
    if (toks.isEmpty) return const [];
    final q = toks.join(' ');
    final alts = [for (final t in toks) _alternatives(t, cfg.synonyms)];
    final cat = filters.category.toLowerCase();
    final byKey = <String, SearchHit>{};

    for (final a in apps) {
      if (cat.isNotEmpty && a.category.toLowerCase() != cat) continue;
      if (filters.minRating > 0 && a.rating < filters.minRating) continue;
      if (filters.noAds && a.hasAds) continue;
      if (filters.hideInstalled && a.packageName.isNotEmpty && installed.contains(a.packageName)) continue;

      final d = _doc(a);
      var total = 0.0;
      var ok = true;
      final marks = <(int, int)>[];
      for (var i = 0; i < toks.length; i++) {
        var s = _tokenScore(toks[i], d, cfg);
        for (final alt in alts[i]) {
          final x = _tokenScore(alt, d, cfg) * 0.9;
          if (x > s) s = x;
        }
        if (s <= 0) {
          ok = false;
          break;
        }
        total += s;
        final at = d.name.indexOf(toks[i]);
        if (at >= 0) marks.add((at, at + toks[i].length));
      }
      if (!ok) continue;
      var score = total / toks.length;
      if (d.nameNorm == q) {
        score += 900;
      } else if (d.nameNorm.startsWith(q)) {
        score += 250;
      } else if (d.nameNorm.contains(q)) {
        score += 120;
      }
      score += (a.isFeatured ? 6 : 0) + (a.isPopular ? 4 : 0) + a.rating * 1.5 + (a.isRecent ? 2 : 0);
      score += a.isFdroid ? 0 : (a.isOrion ? 1 : 3);

      final key = a.packageName.trim().isEmpty ? 'id:${a.id}' : a.packageName.trim().toLowerCase();
      final old = byKey[key];
      if (old == null || _sourceRank(a) < _sourceRank(old.app) || (_sourceRank(a) == _sourceRank(old.app) && score > old.score)) {
        byKey[key] = SearchHit(a, score, _merge(marks));
      }
    }

    final list = byKey.values.toList();
    int byName(SearchHit x, SearchHit y) => x.app.name.toLowerCase().compareTo(y.app.name.toLowerCase());
    list.sort((x, y) {
      int c;
      switch (sort) {
        case SearchSort.rating:
          c = y.app.rating.compareTo(x.app.rating);
        case SearchSort.newest:
          c = y.app.addedAt.compareTo(x.app.addedAt);
        case SearchSort.name:
          c = byName(x, y);
        case SearchSort.best:
          c = y.score.compareTo(x.score);
      }
      if (c != 0) return c;
      c = y.score.compareTo(x.score);
      return c != 0 ? c : byName(x, y);
    });
    return list.length > cfg.maxResults ? list.sublist(0, cfg.maxResults) : list;
  }

  static List<(int, int)> _merge(List<(int, int)> r) {
    if (r.isEmpty) return const [];
    final s = [...r]..sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(int, int)>[s.first];
    for (final x in s.skip(1)) {
      final l = out.last;
      if (x.$1 <= l.$2) {
        out[out.length - 1] = (l.$1, math.max(l.$2, x.$2));
      } else {
        out.add(x);
      }
    }
    return out;
  }

  /// Names close to what was typed ("whatsap" -> "WhatsApp"), for the "Did you mean" line.
  static List<String> didYouMean(String query, Iterable<AppModel> apps, {int max = 3}) {
    final q = words(query).join(' ');
    if (q.length < 3) return const [];
    final maxD = q.length >= 8 ? 3 : (q.length >= 5 ? 2 : 1);
    final found = <(int, String)>[];
    final seen = <String>{};
    var looked = 0;
    for (final a in apps) {
      if (++looked > 3000) break;
      final d = _doc(a);
      var dist = editDistance(q, d.nameNorm, maxD);
      if (dist > maxD) {
        for (final w in d.nameWords) {
          final x = editDistance(q, w, maxD);
          if (x < dist) dist = x;
        }
      }
      if (dist <= maxD && seen.add(d.name)) found.add((dist, a.name));
    }
    found.sort((x, y) => x.$1 != y.$1 ? x.$1.compareTo(y.$1) : x.$2.toLowerCase().compareTo(y.$2.toLowerCase()));
    return [for (final f in found.take(max)) f.$2];
  }

  /// Runs the whole search step inside the catalogue worker. No big list is
  /// ever handed back to the UI — only the small result screenful.
  static SearchResult result(
    Iterable<AppModel> apps,
    String query,
    SearchConfig cfg, {
    SearchFilters filters = const SearchFilters(),
    SearchSort sort = SearchSort.best,
    Set<String> installed = const {},
  }) {
    final hits = search(apps, query, cfg,
        filters: filters, sort: sort, installed: installed);
    if (hits.isNotEmpty || !cfg.showSuggestions) {
      return SearchResult(hits, const <String>[]);
    }
    return SearchResult(hits, didYouMean(query, apps));
  }
}
