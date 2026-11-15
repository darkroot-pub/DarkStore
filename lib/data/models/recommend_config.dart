import 'package:flutter/foundation.dart';

/// How "Suggested for you" works (`app_config` row `recommendConfig`, admin panel -> Suggestions).
/// Everything has a safe default, so an empty or unreadable config still gives sensible rows.
@immutable
class RecommendConfig {
  final bool enabled; // master switch for every suggestion row
  final bool showForYou, showBecause, showSimilar, showTrending;
  final bool hideInstalled; // never suggest an app the phone already has
  final int maxItems; // apps per row
  final int maxPerCategory; // variety: at most this many of one category per row (0 = no cap)
  final int explore; // 0-100: how much the daily shuffle may change the order
  final double wCategory, wDeveloper, wText, wRating, wFeatured, wPopular, wFresh, wSaved;
  final List<String> pinned; // apps the admin always puts first
  final Set<String> blocked; // apps never suggested
  final String forYouTitle, becauseTitle, similarTitle, trendingTitle;

  const RecommendConfig({
    this.enabled = true,
    this.showForYou = true,
    this.showBecause = true,
    this.showSimilar = true,
    this.showTrending = true,
    this.hideInstalled = true,
    this.maxItems = 10,
    this.maxPerCategory = 4,
    this.explore = 10,
    this.wCategory = 3,
    this.wDeveloper = 2,
    this.wText = 2,
    this.wRating = 1,
    this.wFeatured = 1,
    this.wPopular = 1,
    this.wFresh = 1,
    this.wSaved = 1.5,
    this.pinned = const [],
    this.blocked = const {},
    this.forYouTitle = '',
    this.becauseTitle = '',
    this.similarTitle = '',
    this.trendingTitle = '',
  });

  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    if (t == 'true' || t == '1') return true;
    if (t == 'false' || t == '0') return false;
    return d;
  }

  static double _d(dynamic v, double d, double lo, double hi) {
    final n = v is num ? v.toDouble() : double.tryParse('$v');
    if (n == null || n.isNaN) return d;
    return n.clamp(lo, hi).toDouble();
  }

  static int _i(dynamic v, int d, int lo, int hi) => _d(v, d.toDouble(), lo.toDouble(), hi.toDouble()).round();

  /// Accepts a JSON list or a text with commas / spaces / new lines between the ids.
  static List<String> ids(dynamic v) {
    final raw = v is List ? v.map((e) => '$e') : '${v ?? ''}'.split(RegExp(r'[,\s]+'));
    final out = <String>[];
    for (final e in raw) {
      final t = e.trim();
      if (t.isNotEmpty && !out.contains(t)) out.add(t);
    }
    return out;
  }

  factory RecommendConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const RecommendConfig();
    const d = RecommendConfig();
    return RecommendConfig(
      enabled: _b(m['enabled'], true),
      showForYou: _b(m['showForYou'], true),
      showBecause: _b(m['showBecause'], true),
      showSimilar: _b(m['showSimilar'], true),
      showTrending: _b(m['showTrending'], true),
      hideInstalled: _b(m['hideInstalled'], true),
      maxItems: _i(m['maxItems'], d.maxItems, 3, 30),
      maxPerCategory: _i(m['maxPerCategory'], d.maxPerCategory, 0, 30),
      explore: _i(m['explore'], d.explore, 0, 100),
      wCategory: _d(m['wCategory'], d.wCategory, 0, 10),
      wDeveloper: _d(m['wDeveloper'], d.wDeveloper, 0, 10),
      wText: _d(m['wText'], d.wText, 0, 10),
      wRating: _d(m['wRating'], d.wRating, 0, 10),
      wFeatured: _d(m['wFeatured'], d.wFeatured, 0, 10),
      wPopular: _d(m['wPopular'], d.wPopular, 0, 10),
      wFresh: _d(m['wFresh'], d.wFresh, 0, 10),
      wSaved: _d(m['wSaved'], d.wSaved, 0, 10),
      pinned: ids(m['pinned']),
      blocked: ids(m['blocked']).toSet(),
      forYouTitle: '${m['forYouTitle'] ?? ''}'.trim(),
      becauseTitle: '${m['becauseTitle'] ?? ''}'.trim(),
      similarTitle: '${m['similarTitle'] ?? ''}'.trim(),
      trendingTitle: '${m['trendingTitle'] ?? ''}'.trim(),
    );
  }
}
