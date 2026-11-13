import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/profile_ui_config.dart';
import '../../data/supabase/sb.dart';

/// The admin-controlled design of the profile card. Shows the last known design at once
/// (kept on the phone), refreshes live when the admin saves, and falls back to the
/// built-in look when there is no config or it cannot be read.
final profileUiProvider = StreamProvider<ProfileUiConfig>((ref) {
  return Sb.live<ProfileUiConfig>(
    tables: const ['app_config'],
    cacheKey: 'profile_ui',
    poll: const Duration(minutes: 3),
    fetch: () async => await Sb.c
        .from('app_config')
        .select('value')
        .eq('key', 'profileUiConfig')
        .limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return ProfileUiConfig.fromMap(v is Map ? v : const {});
    },
  );
});
