import '../../data/supabase/sb.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/event_config.dart';

/// Reads the launch event. Never blocks app start: callers fire it in the
/// background and simply get `null` when there is no open event.
class EventService {
  EventService._();
  static final instance = EventService._();

  static const _seenKey = 'event_seen_ids';

  Future<EventConfig?> fetchOpenEvent() async {
    try {
      final r = Sb.rows(await Sb.c
          .from('app_config')
          .select('value')
          .eq('key', 'eventConfig')
          .limit(1)
          .timeout(const Duration(seconds: 6)));
      if (r.isEmpty || r.first['value'] is! Map) return null;
      final cfg = EventConfig.fromMap(r.first['value'] as Map);
      if (!cfg.isOpen()) return null;
      if (cfg.showOnce && await _wasSeen(cfg)) return null;
      return cfg;
    } catch (e) {
      debugPrint('event fetch: $e');
      return null; // open the app normally
    }
  }

  String _key(EventConfig c) =>
      c.id.isNotEmpty ? c.id : '${c.title}|${c.mediaUrl}';

  Future<bool> _wasSeen(EventConfig c) async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_seenKey) ?? const []).contains(_key(c));
  }

  Future<void> markSeen(EventConfig c) async {
    final p = await SharedPreferences.getInstance();
    final l = List<String>.of(p.getStringList(_seenKey) ?? const []);
    if (!l.contains(_key(c))) l.add(_key(c));
    await p.setStringList(_seenKey, l.length > 30 ? l.sublist(l.length - 30) : l);
  }
}
