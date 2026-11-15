import 'dart:math' as math;

import '../../data/models/app_model.dart';
import '../../data/models/recommend_config.dart';

/// What the phone knows about the person. It never leaves the phone: the suggestions are
/// computed here, from the installed apps, the saved list and the pages recently opened.
class Signals {
  final Set<String> installedPackages;
  final List<String> savedIds; // newest first
  final List<String> viewedIds; // most recent first
  const Signals({
    this.installedPackages = const {},
    this.savedIds = const [],
    this.viewedIds = const [],
  });
}

/// One suggested app and the main reason for it (shown under the row).
class Suggestion {
  final AppModel app;
  final double score;

  /// cat | dev | similar | popular | featured | fresh | rating | pick
  final String reason;
  const Suggestion(this.app, this.score, this.reason);
}

class _Profile {
  final Map<String, double> cat = {}, dev = {}, tok = {};
  bool get isEmpty => cat.isEmpty && dev.isEmpty && tok.isEmpty;
}

/// Content-based recommender with a few honest signals and weights the admin can tune:
///   * taste profile: categories, developers and words of the apps the person has
///     (installed, saved, recently opened), normalised to 0..1
///   * quality: rating, featured, popular, how new the app is
///   * pinned apps first, blocked apps never, installed apps hidden (when asked)
///   * a small daily shuffle (stable for one person for one day) so rows do not go stale
///   * variety: no more than N apps of the same category in a row
/// With no history at all (a new person) the personal part is zero and the row is simply the
/// best, newest and featured apps. Pure Dart, no Flutter, easy to test.
class Recommender {
  Recommender._();

  static const _stop = {
    'the', 'and', 'for', 'with', 'that', 'this', 'you', 'your', 'are', 'from', 'app', 'apps',
    'android', 'free', 'use', 'can', 'all', 'any', 'new', 'more', 'get', 'has', 'have', 'will',
    'its', 'our', 'not', 'but', 'was', 'one', 'into', 'out', 'also', 'best', 'now',
  };

  static final _split = RegExp(r'[^a-z0-9]+');

  static Set<String> _tokens(AppModel a, Map<String, Set<String>> cache) {
    return cache.putIfAbsent(a.id, () {
      final text = '${a.name} ${a.name} ${a.category} ${a.description.length > 240 ? a.description.substring(0, 240) : a.description}';
      return {
        for (final t in text.toLowerCase().split(_split))
          if (t.length >= 3 && !_stop.contains(t)) t,
      };
    });
  }

  static String _devKey(AppModel a) {
    final d = a.submittedBy.isNotEmpty ? a.submittedBy : a.developer;
    return d.trim().toLowerCase();
  }

  static double _fresh(AppModel a, DateTime now) {
    if (a.addedAt > 0) {
      final days = (now.millisecondsSinceEpoch - a.addedAt) / 86400000.0;
      return math.exp(-math.max(0, days) / 30.0);
    }
    return a.isRecent ? 0.5 : 0.0;
  }

  /// Same person + same day + same app = same number, so the order only moves when the day does.
  static double _jitter(String uid, DateTime now, String appId) {
    var h = 0x811C9DC5;
    for (final c in '$uid|${now.year}-${now.month}-${now.day}|$appId'.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return (h % 1000) / 1000.0;
  }

  static bool _eligible(AppModel a, RecommendConfig c, Signals s) {
    if (!a.isPublic || a.isUpcoming || a.isFdroid || a.isOrion) return false;
    if (c.blocked.contains(a.id)) return false;
    if (c.hideInstalled && a.packageName.isNotEmpty && s.installedPackages.contains(a.packageName)) return false;
    return true;
  }

  static _Profile _profile(List<AppModel> all, Signals s, RecommendConfig c, Map<String, Set<String>> cache) {
    final byId = {for (final a in all) a.id: a};
    final byPkg = {for (final a in all) if (a.packageName.isNotEmpty) a.packageName: a};
    final weight = <String, double>{}; // app id -> how much it says about the person
    void put(AppModel? a, double w) {
      if (a == null || w <= 0) return;
      if (w > (weight[a.id] ?? 0)) weight[a.id] = w;
    }

    for (final p in s.installedPackages) {
      put(byPkg[p], 1.0);
    }
    for (final id in s.savedIds) {
      put(byId[id], c.wSaved.clamp(0.0, 3.0).toDouble() / 1.5);
    }
    for (var i = 0; i < s.viewedIds.length; i++) {
      put(byId[s.viewedIds[i]], 0.6 * math.pow(0.92, i).toDouble());
    }

    final p = _Profile();
    for (final e in weight.entries) {
      final a = byId[e.key]!;
      p.cat[a.category] = (p.cat[a.category] ?? 0) + e.value;
      final d = _devKey(a);
      if (d.isNotEmpty) p.dev[d] = (p.dev[d] ?? 0) + e.value;
      for (final t in _tokens(a, cache)) {
        p.tok[t] = (p.tok[t] ?? 0) + e.value;
      }
    }
    void norm(Map<String, double> m) {
      if (m.isEmpty) return;
      final mx = m.values.reduce(math.max);
      if (mx <= 0) return;
      m.updateAll((_, v) => v / mx);
    }

    norm(p.cat);
    norm(p.dev);
    norm(p.tok);
    return p;
  }

  static List<Suggestion> _diversify(List<Suggestion> sorted, RecommendConfig c) {
    final out = <Suggestion>[];
    final held = <Suggestion>[];
    final per = <String, int>{};
    for (final x in sorted) {
      if (out.length >= c.maxItems) break;
      final n = per[x.app.category] ?? 0;
      if (c.maxPerCategory > 0 && n >= c.maxPerCategory) {
        held.add(x);
        continue;
      }
      per[x.app.category] = n + 1;
      out.add(x);
    }
    for (final x in held) {
      if (out.length >= c.maxItems) break;
      out.add(x);
    }
    return out;
  }

  static List<Suggestion> _pinnedFirst(List<Suggestion> picked, List<AppModel> all, RecommendConfig c, Signals s) {
    if (c.pinned.isEmpty) return picked;
    final byId = {for (final a in all) a.id: a};
    final pins = <Suggestion>[
      for (final id in c.pinned)
        if (byId[id] != null && _eligible(byId[id]!, c, s)) Suggestion(byId[id]!, 1000, 'pick'),
    ];
    final ids = pins.map((e) => e.app.id).toSet();
    return [...pins, ...picked.where((e) => !ids.contains(e.app.id))].take(c.maxItems).toList();
  }

  static String _topReason(Map<String, double> parts) {
    var best = 'popular';
    var bv = 0.0;
    parts.forEach((k, v) {
      if (v > bv) {
        bv = v;
        best = k;
      }
    });
    return best;
  }

  /// The "Suggested for you" row.
  static List<Suggestion> forYou(List<AppModel> all, Signals s, RecommendConfig c, {String uid = '', DateTime? now}) {
    final t = now ?? DateTime.now();
    final cache = <String, Set<String>>{};
    final prof = _profile(all, s, c, cache);
    final span = c.wCategory + c.wDeveloper + c.wText + c.wRating + c.wFeatured + c.wPopular + c.wFresh;
    final out = <Suggestion>[];
    final saved = s.savedIds.toSet();
    for (final a in all) {
      if (!_eligible(a, c, s) || saved.contains(a.id)) continue; // already in "Saved for later"
      final tk = _tokens(a, cache);
      var text = 0.0;
      if (tk.isNotEmpty && prof.tok.isNotEmpty) {
        var sum = 0.0;
        for (final w in tk) {
          sum += prof.tok[w] ?? 0;
        }
        text = (sum / math.sqrt(tk.length)).clamp(0.0, 1.0).toDouble();
      }
      final parts = <String, double>{
        'cat': c.wCategory * (prof.cat[a.category] ?? 0),
        'dev': c.wDeveloper * (prof.dev[_devKey(a)] ?? 0),
        'similar': c.wText * text,
        'rating': c.wRating * (a.rating / 5.0).clamp(0.0, 1.0).toDouble(),
        'featured': a.isFeatured ? c.wFeatured : 0.0,
        'popular': a.isPopular ? c.wPopular : 0.0,
        'fresh': c.wFresh * _fresh(a, t),
      };
      final base = parts.values.fold<double>(0, (x, y) => x + y);
      final noise = _jitter(uid, t, a.id) * (c.explore / 100.0) * span * 0.4;
      // A personal reason is only given when the person part really leads
      final personal = parts['cat']! + parts['dev']! + parts['similar']!;
      final reason = prof.isEmpty || personal < 0.5 ? _topReason({'rating': parts['rating']!, 'featured': parts['featured']!, 'popular': parts['popular']!, 'fresh': parts['fresh']!}) : _topReason({'cat': parts['cat']!, 'dev': parts['dev']!, 'similar': parts['similar']!});
      out.add(Suggestion(a, base + noise, reason));
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return _pinnedFirst(_diversify(out, c), all, c, s);
  }

  /// "Similar apps" for the page of [seed] (and "Because you ...").
  static List<Suggestion> similarTo(AppModel seed, List<AppModel> all, Signals s, RecommendConfig c, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final cache = <String, Set<String>>{};
    final st = _tokens(seed, cache);
    final out = <Suggestion>[];
    for (final a in all) {
      if (a.id == seed.id || !_eligible(a, c, s)) continue;
      final sameCat = a.category == seed.category && a.category.isNotEmpty;
      final sameDev = _devKey(a).isNotEmpty && _devKey(a) == _devKey(seed);
      final at = _tokens(a, cache);
      var overlap = 0.0;
      if (st.isNotEmpty && at.isNotEmpty) {
        var n = 0;
        for (final w in at) {
          if (st.contains(w)) n++;
        }
        overlap = n / math.sqrt(st.length * at.length);
      }
      final sim = (sameCat ? c.wCategory : 0.0) + (sameDev ? c.wDeveloper : 0.0) + c.wText * overlap.clamp(0.0, 1.0);
      if (sim <= 0) continue; // nothing in common: not "similar"
      final quality = 0.3 * (c.wRating * (a.rating / 5.0).clamp(0.0, 1.0) + (a.isFeatured ? c.wFeatured : 0) + (a.isPopular ? c.wPopular : 0) + c.wFresh * _fresh(a, t));
      out.add(Suggestion(a, sim + quality, sameCat ? 'cat' : (sameDev ? 'dev' : 'similar')));
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return out.take(c.maxItems).toList();
  }

  /// New and rising: recent, popular and well-rated apps; the same for everybody.
  static List<Suggestion> trending(List<AppModel> all, Signals s, RecommendConfig c, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final out = <Suggestion>[];
    for (final a in all) {
      if (!_eligible(a, c, s)) continue;
      final f = _fresh(a, t);
      if (f < 0.2 && !a.isPopular && !a.isRecent) continue;
      final parts = <String, double>{
        'fresh': 2 * c.wFresh * f,
        'popular': a.isPopular ? c.wPopular : 0.0,
        'rating': c.wRating * (a.rating / 5.0).clamp(0.0, 1.0).toDouble(),
        'featured': a.isFeatured ? c.wFeatured : 0.0,
      };
      out.add(Suggestion(a, parts.values.fold<double>(0, (x, y) => x + y), _topReason(parts)));
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return _pinnedFirst(_diversify(out, c), all, c, s);
  }

  /// The app a "Because you ..." row is built around: the most recently opened one, then the
  /// newest saved one, then any installed DarkStore app. Returns the app and `viewed|saved|installed`.
  static (AppModel, String)? seedFor(List<AppModel> all, Signals s, RecommendConfig c) {
    final byId = {for (final a in all) a.id: a};
    final cands = <(AppModel, String)>[
      for (final id in s.viewedIds.take(3))
        if (byId[id] != null) (byId[id]!, 'viewed'),
      for (final id in s.savedIds.take(2))
        if (byId[id] != null) (byId[id]!, 'saved'),
      for (final a in all)
        if (a.packageName.isNotEmpty && s.installedPackages.contains(a.packageName) && a.isPublic) (a, 'installed'),
    ];
    for (final e in cands.take(8)) {
      if (similarTo(e.$1, all, s, c).length >= 3) return e;
    }
    return null;
  }
}
