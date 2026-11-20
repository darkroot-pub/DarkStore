import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/l10n.dart';
import '../core/recommend/recommender.dart';
import '../core/state/announce_provider.dart';
import '../core/state/perf_settings.dart';
import '../core/state/recommend_provider.dart';
import '../data/models/app_box_config.dart';
import '../data/models/app_model.dart';
import '../data/models/recommend_config.dart';
import 'store_scaffold.dart';

/// Short label under a suggested app: why it is in the row ("More Games", "From Sam", "New").
String reasonLabel(WidgetRef ref, Suggestion s) {
  switch (s.reason) {
    case 'cat':
      return ref.tr('rec_r_cat', [s.app.category]);
    case 'dev':
      return ref.tr('rec_r_dev', [s.app.developer.isNotEmpty ? s.app.developer : s.app.submittedBy]);
    case 'similar':
      return ref.tr('rec_r_similar');
    case 'featured':
      return ref.tr('rec_r_featured');
    case 'fresh':
      return ref.tr('rec_r_fresh');
    case 'rating':
      return ref.tr('rec_r_rating');
    case 'pick':
      return ref.tr('rec_r_pick');
    default:
      return ref.tr('rec_r_popular');
  }
}

/// A titled horizontal row of suggested apps (Home and the app page). Draws nothing when empty.
class SuggestionShelf extends ConsumerWidget {
  final String title;
  final List<Suggestion> items;

  /// Unique per row on one page: used for the hero animation tags.
  final String from;
  final bool showReason;
  final double horizontalInset;

  const SuggestionShelf({
    super.key,
    required this.title,
    required this.items,
    required this.from,
    this.showReason = true,
    this.horizontalInset = 16,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionTitle(title),
        SizedBox(
          height: (ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig())
              .shelfHeight(MediaQuery.textScalerOf(context).scale(1)),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(400),
            addAutomaticKeepAlives: false,
            padding: EdgeInsets.symmetric(horizontal: horizontalInset),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final s = items[i];
              final a = s.app;
              return RepaintBoundary(
                child: AppTileCard(
                  key: ValueKey('$from-${a.id}'),
                  name: a.name,
                  logo: a.logo,
                  subtitle: showReason ? reasonLabel(ref, s) : (a.sizeLabel.isNotEmpty ? a.sizeLabel : a.category),
                  tag: AppBoxConfig.tagFor(a),
                  heroTag: '$from-${a.id}',
                  onTap: () => context.push('/app/${a.id}', extra: '$from-${a.id}'),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "Similar apps" at the bottom of an app page.
class SimilarAppsShelf extends ConsumerWidget {
  final AppModel app;
  const SimilarAppsShelf({super.key, required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(similarAppsProvider(app));
    if (items.isEmpty) return const SizedBox.shrink();
    final cfg = ref.watch(recommendConfigProvider).valueOrNull ?? const RecommendConfig();
    return SuggestionShelf(
      title: cfg.similarTitle.isNotEmpty ? cfg.similarTitle : ref.tr('rec_similar'),
      items: items,
      from: 'similar-${app.id}',
    );
  }
}
