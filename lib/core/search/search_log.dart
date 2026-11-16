import '../../data/supabase/sb.dart';

/// Tells the database which words people search (never who), so the admin can see what
/// people look for and what they do not find. Quiet: any failure is ignored, and the
/// database drops repeats and floods by itself.
class SearchLog {
  SearchLog._();

  static Future<void> log(String term, int results) async {
    final t = term.trim();
    if (t.length < 2) return;
    try {
      if (!await Sb.waitForAuth(tries: 1)) return;
      await Sb.c.rpc('log_search', params: {'p_term': t, 'p_results': results});
    } catch (_) {}
  }

  /// Words many people search that found something (the "Trending searches" chips).
  static Future<List<String>> trending({int days = 7, int limit = 8, int minUsers = 2}) async {
    try {
      if (!await Sb.waitForAuth(tries: 2)) return const [];
      final r = await Sb.c.rpc('trending_searches', params: {'p_days': days, 'p_limit': limit, 'p_min_users': minUsers});
      if (r is List) return [for (final e in r) '$e'.trim()].where((e) => e.isNotEmpty).toList();
    } catch (_) {}
    return const [];
  }
}
