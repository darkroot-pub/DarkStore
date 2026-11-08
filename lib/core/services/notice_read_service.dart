import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which notices were opened (Kotlin: `markNoticeRead` /
/// `markAllNoticesRead`). Stored locally, per device.
class ReadNoticeIdsNotifier extends Notifier<Set<String>> {
  static const _key = 'read_notice_ids';

  @override
  Set<String> build() {
    _load();
    return <String>{};
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final list = p.getStringList(_key) ?? const <String>[];
      state = {...state, ...list};
    } catch (_) {}
  }

  Future<void> markRead(Iterable<String> ids) async {
    final next = {...state, ...ids};
    if (next.length == state.length) return;
    state = next;
    try {
      final p = await SharedPreferences.getInstance();
      final all = next.toList();
      // keep the list bounded
      final trimmed = all.length > 500 ? all.sublist(all.length - 500) : all;
      await p.setStringList(_key, trimmed);
    } catch (_) {}
  }
}
