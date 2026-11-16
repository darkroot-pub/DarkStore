import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/search_config.dart';
import '../search/search_log.dart';
import 'announce_provider.dart';

/// Words shown as "Trending searches": the admin's own words first, then what many people
/// searched in the last week (when the admin leaves that on).
final trendingSearchesProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  final cfg = ref.watch(searchConfigProvider).valueOrNull ?? const SearchConfig();
  if (!cfg.showTrending) return const [];
  final out = <String>[...cfg.trending];
  if (cfg.autoTrending) {
    final auto = await SearchLog.trending(minUsers: cfg.minUsers);
    for (final w in auto) {
      if (!out.any((x) => x.toLowerCase() == w.toLowerCase())) out.add(w);
    }
  }
  return out.take(10).toList();
});
