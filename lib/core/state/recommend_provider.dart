import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_model.dart';
import '../../data/models/recommend_config.dart';
import '../recommend/recommender.dart';
import '../recommend/view_history.dart';
import '../utils/providers.dart';
import 'announce_provider.dart';
import 'installed_snapshot.dart';
import 'wishlist_providers.dart';

/// Everything the suggestion rows need, gathered once. Rebuilds when the catalogue, the
/// settings, the installed apps, the saved list or the opened-pages list change.
class RecoInput {
  final List<AppModel> apps;
  final RecommendConfig config;
  final Signals signals;
  final String uid;
  const RecoInput(this.apps, this.config, this.signals, this.uid);
}

final recoInputProvider = Provider.autoDispose<RecoInput>((ref) {
  final apps = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
  final cfg = ref.watch(recommendConfigProvider).valueOrNull ?? const RecommendConfig();
  final installed = ref.watch(installedSnapshotProvider).valueOrNull?.keys.toSet() ?? const <String>{};
  final saved = ref.watch(wishlistProvider);
  final viewed = ref.watch(viewHistoryProvider);
  final uid = ref.watch(currentUserProvider)?.uid ?? '';
  return RecoInput(apps, cfg, Signals(installedPackages: installed, savedIds: saved, viewedIds: viewed), uid);
});

/// "Suggested for you". Empty when suggestions are off.
final forYouProvider = Provider.autoDispose<List<Suggestion>>((ref) {
  final i = ref.watch(recoInputProvider);
  if (!i.config.enabled || !i.config.showForYou || i.apps.isEmpty) return const [];
  try {
    return Recommender.forYou(i.apps, i.signals, i.config, uid: i.uid);
  } catch (_) {
    return const []; // a suggestion problem must never break Home
  }
});

/// "New and rising".
final trendingProvider = Provider.autoDispose<List<Suggestion>>((ref) {
  final i = ref.watch(recoInputProvider);
  if (!i.config.enabled || !i.config.showTrending || i.apps.isEmpty) return const [];
  try {
    return Recommender.trending(i.apps, i.signals, i.config);
  } catch (_) {
    return const [];
  }
});

/// A "Because you ..." row: the seed app, why it was chosen (`viewed|saved|installed`) and the suggestions.
class BecauseRow {
  final AppModel seed;
  final String kind;
  final List<Suggestion> items;
  const BecauseRow(this.seed, this.kind, this.items);
}

final becauseProvider = Provider.autoDispose<BecauseRow?>((ref) {
  final i = ref.watch(recoInputProvider);
  if (!i.config.enabled || !i.config.showBecause || i.apps.isEmpty) return null;
  try {
    final seed = Recommender.seedFor(i.apps, i.signals, i.config);
    if (seed == null) return null;
    return BecauseRow(seed.$1, seed.$2, Recommender.similarTo(seed.$1, i.apps, i.signals, i.config));
  } catch (_) {
    return null;
  }
});

/// "Similar apps" on the page of one app.
final similarAppsProvider = Provider.autoDispose.family<List<Suggestion>, AppModel>((ref, seed) {
  final i = ref.watch(recoInputProvider);
  if (!i.config.enabled || !i.config.showSimilar || i.apps.isEmpty) return const [];
  try {
    return Recommender.similarTo(seed, i.apps, i.signals, i.config);
  } catch (_) {
    return const [];
  }
});
