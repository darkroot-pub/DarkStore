import 'package:shared_preferences/shared_preferences.dart';

/// Recent searches, saved on the phone (most recent first, no duplicates, max 15).
class SearchHistory {
  SearchHistory._();
  static const _k = 'search_history_v1';
  static const max = 15;

  static Future<List<String>> load() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_k) ?? <String>[];
  }

  static Future<List<String>> add(String q) async {
    final t = q.trim();
    if (t.length < 2) return load();
    final p = await SharedPreferences.getInstance();
    final l = (p.getStringList(_k) ?? <String>[]).where((x) => x.toLowerCase() != t.toLowerCase()).toList();
    l.insert(0, t);
    if (l.length > max) l.removeRange(max, l.length);
    await p.setStringList(_k, l);
    return l;
  }

  static Future<List<String>> remove(String q) async {
    final p = await SharedPreferences.getInstance();
    final l = (p.getStringList(_k) ?? <String>[]).where((x) => x != q).toList();
    await p.setStringList(_k, l);
    return l;
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_k);
}
