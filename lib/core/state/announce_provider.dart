import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/announce_config.dart';
import '../../data/models/feature_flags.dart';
import '../../data/supabase/sb.dart';

Stream<T> _configStream<T>(String key, String cache, T Function(Map<dynamic, dynamic>) make) {
  return Sb.live<T>(
    tables: const ['app_config'],
    cacheKey: cache,
    poll: const Duration(minutes: 3),
    fetch: () async => await Sb.c.from('app_config').select('value').eq('key', key).limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return make(v is Map ? v : const {});
    },
  );
}

/// The Home announcement strip (admin panel -> Announce).
final announceProvider = StreamProvider<AnnounceConfig>(
    (ref) => _configStream<AnnounceConfig>('announceConfig', 'announce', AnnounceConfig.fromMap));

/// Feature switches (admin panel -> Features).
final featureFlagsProvider = StreamProvider<FeatureFlags>(
    (ref) => _configStream<FeatureFlags>('featureFlags', 'feature_flags', FeatureFlags.fromMap));
