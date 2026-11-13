import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/nav_ui_config.dart';
import '../../data/supabase/sb.dart';

/// The admin-controlled design of the bottom bar (festival / event looks). Shows the
/// last known design at once, refreshes live when the admin saves, and falls back to
/// the built-in bar when there is no config or it cannot be read.
final navUiProvider = StreamProvider<NavUiConfig>((ref) {
  return Sb.live<NavUiConfig>(
    tables: const ['app_config'],
    cacheKey: 'nav_ui',
    poll: const Duration(minutes: 3),
    fetch: () async => await Sb.c
        .from('app_config')
        .select('value')
        .eq('key', 'navUiConfig')
        .limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return NavUiConfig.fromMap(v is Map ? v : const {});
    },
  );
});
