import 'package:flutter/foundation.dart';

/// How search behaves (`app_config` row `searchConfig`, admin panel -> Search).
/// Every value has a safe default, so a missing or half-filled config changes nothing.
@immutable
class SearchConfig {
  final bool fuzzy; // forgive small typos ("whatsap" finds WhatsApp)
  final bool searchDescriptions; // also look in the app description
  final bool showSuggestions; // "Did you mean ...?" and related apps when nothing matches
  final bool showTrending; // the "Trending searches" chips
  final bool autoTrending; // add what many people search (from the database) to the chips
  final bool logSearches; // send the search word (never the person) to the admin statistics
  final int maxResults;
  final int minUsers; // a word is "trending" only after this many different people searched it
  final List<String> trending; // words the admin always shows first
  final List<List<String>> synonyms; // groups of words that mean the same ("wa", "whatsapp")
  final String hint; // custom text inside the search box ('' = translated default)

  const SearchConfig({
    this.fuzzy = true,
    this.searchDescriptions = true,
    this.showSuggestions = true,
    this.showTrending = true,
    this.autoTrending = true,
    this.logSearches = true,
    this.maxResults = 120,
    this.minUsers = 2,
    this.trending = const [],
    this.synonyms = const [],
    this.hint = '',
  });

  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    if (t == 'true' || t == '1') return true;
    if (t == 'false' || t == '0') return false;
    return d;
  }

  static int _i(dynamic v, int d, int lo, int hi) {
    final n = v is num ? v.toInt() : int.tryParse('$v');
    return n == null ? d : n.clamp(lo, hi).toInt();
  }

  /// "one, two\nthree" or a JSON list -> trimmed unique words.
  static List<String> words(dynamic v) {
    final raw = v is List ? v.map((e) => '$e') : '${v ?? ''}'.split(RegExp(r'[,\n]+'));
    final out = <String>[];
    for (final e in raw) {
      final t = e.trim();
      if (t.isNotEmpty && !out.any((x) => x.toLowerCase() == t.toLowerCase())) out.add(t);
    }
    return out;
  }

  /// One group per line: `whatsapp, wa, whats app` (also `a = b`). Words are lower-cased.
  static List<List<String>> parseSynonyms(dynamic v) {
    final lines = v is List ? v.map((e) => '$e').toList() : '${v ?? ''}'.split(RegExp(r'[\n;]+'));
    final out = <List<String>>[];
    for (final l in lines) {
      final g = l.split(RegExp(r'[,=]')).map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toSet().toList();
      if (g.length >= 2) out.add(g);
    }
    return out;
  }

  factory SearchConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const SearchConfig();
    const d = SearchConfig();
    return SearchConfig(
      fuzzy: _b(m['fuzzy'], d.fuzzy),
      searchDescriptions: _b(m['searchDescriptions'], d.searchDescriptions),
      showSuggestions: _b(m['showSuggestions'], d.showSuggestions),
      showTrending: _b(m['showTrending'], d.showTrending),
      autoTrending: _b(m['autoTrending'], d.autoTrending),
      logSearches: _b(m['logSearches'], d.logSearches),
      maxResults: _i(m['maxResults'], d.maxResults, 20, 300),
      minUsers: _i(m['minUsers'], d.minUsers, 1, 50),
      trending: words(m['trending']).take(12).toList(),
      synonyms: parseSynonyms(m['synonyms']),
      hint: '${m['hint'] ?? ''}'.trim(),
    );
  }
}
