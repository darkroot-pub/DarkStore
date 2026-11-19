import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/premium_ui_config.dart';
import '../../data/supabase/sb.dart';

/// The admin-designed Premium card. Last known design shows at once (kept on the phone), refreshes live
/// when the admin saves, and falls back to the built-in card when nothing is set or it cannot be read.
final premiumUiProvider = StreamProvider<PremiumUiConfig>((ref) {
  return Sb.live<PremiumUiConfig>(
    tables: const ['app_config'],
    cacheKey: 'premium_ui',
    poll: const Duration(minutes: 3),
    fetch: () async => await Sb.c.from('app_config').select('value').eq('key', 'premiumUiConfig').limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return PremiumUiConfig.fromMap(v is Map ? v : const {});
    },
  );
});
