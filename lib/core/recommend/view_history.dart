import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apps whose page the person opened (most recent first, max 30), kept on the phone only.
/// It feeds "Suggested for you" and "Because you looked at ...".
class ViewHistoryNotifier extends Notifier<List<String>> {
  static const _key = 'view_history_v1';
  static const max = 30;

  @override
  List<String> build() {
    _load();
    return const <String>[];
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getStringList(_key) ?? const <String>[];
      // anything opened before the load finished stays on top
      state = [...state, ...saved.where((e) => !state.contains(e))].take(max).toList();
    } catch (_) {}
  }

  /// Call when an app page opens. Cheap: skipped when it is already the newest entry.
  Future<void> add(String id) async {
    if (id.isEmpty || id.startsWith('fdroid_') || id.startsWith('orion_')) return;
    if (state.isNotEmpty && state.first == id) return;
    state = [id, ...state.where((e) => e != id)].take(max).toList();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_key, state);
    } catch (_) {}
  }

  Future<void> clear() async {
    state = const <String>[];
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_key);
    } catch (_) {}
  }
}

final viewHistoryProvider = NotifierProvider<ViewHistoryNotifier, List<String>>(ViewHistoryNotifier.new);
