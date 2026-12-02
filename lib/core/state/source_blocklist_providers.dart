import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/supabase/sb.dart';
import '../catalog/blocklist.dart';

/// The admin's list of hidden Orion / F-Droid apps, live from `app_config.sourceBlocklist`.
/// One small row; it changes only when the admin edits the list.
final sourceBlocklistProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  return Sb.live<List<Map<String, dynamic>>>(
    tables: const ['app_config'],
    fetch: () async => await Sb.c.from('app_config').select('value').eq('key', 'sourceBlocklist').limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      final items = v is Map ? v['items'] : null;
      return [
        if (items is List)
          for (final i in items)
            if (i is Map) {for (final e in i.entries) '${e.key}': e.value},
      ];
    },
  );
});

/// The tokens in force (see [SourceBlocklist.tokens]); catalogue screens watch this to drop hidden apps.
final blockedTokensProvider = StateProvider<Set<String>>((ref) => SourceBlocklist.current);
