import 'package:flutter/material.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../core/utils/game_categories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../widgets/developer_name_text.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../fdroid/presentation/widgets/fdroid_feed.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/error_view.dart';
import '../../../collections/presentation/widgets/collection_strip.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../orion/presentation/widgets/orion_sections.dart';
import '../../../orion/presentation/widgets/orion_motion.dart';
import '../../../../widgets/category_shelves.dart';
import '../../../../widgets/ds_app_row.dart';
import '../../../../widgets/home_banners.dart';
import '../../../../widgets/home_skeleton.dart';
import '../../../../core/state/source_settings.dart';
import '../../../../widgets/home_source_bar.dart';
import '../../../../widgets/new_arrivals.dart';
import '../../../../widgets/updates_deck.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/catalog/catalog_worker.dart';
import '../../../../core/state/wishlist_providers.dart';
import '../../../../widgets/wishlist_button.dart';
import '../../../../widgets/announce_strip.dart';
import '../../../../widgets/suggestion_shelf.dart';
import '../../../../core/recommend/recommender.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../data/models/app_box_config.dart';
import '../../../../core/state/recommend_provider.dart';
import '../../../../data/models/home_layout.dart';
import '../../../../data/models/recommend_config.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with FeedScroll<HomeScreen> {
  String _category = 'All';

  /// Which data source this section of Home is showing. Switching it swaps in a
  /// feed built by the catalogue worker for that source only.
  HomeSource _source = HomeSource.darkstore;

  /// Sort of the DarkStore "All apps" list: 0 newest, 1 top rated, 2 A-Z.
  int _dsSort = 0;

  /// Bumped on every category pick; list rows and shelves get new reveal ids,
  /// so their entrance animation replays each time instead of only once.
  int _catEpoch = 0;
  final Map<String, HomeFeed> _feedCache = {};
  @override
  void initState() {
    super.initState();
    initFeedScroll(1);
  }

  @override
  void dispose() {
    disposeFeedScroll();
    super.dispose();
  }

  /// Switching source is a pure view change: the feed provider is re-keyed and
  /// the worker answers with only that source's apps. Scroll up first so the
  /// new section never appears halfway down the old one.
  Future<void> _pickSource(HomeSource source) async {
    if (source == _source) return;
    if (feedScroll.hasClients && feedScroll.offset > 8) {
      await feedScroll.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
    if (!mounted) return;
    setState(() => _source = source);
  }

  /// Source bar + a helpful card for a source that is currently switched off.
  Widget _disabledView(
    BuildContext context,
    WidgetRef ref,
    List<AppModel> apps, {
    required bool orionOn,
    required bool fdOn,
  }) {
    return FeedFade(
      hidden: feedHidden,
      child: ListView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        children: [
          _sourceBar(apps, const {}, orionOn: orionOn, fdOn: fdOn),
          SourceDisabledCard(
            source: _source,
            onEnable: () async {
              await setSourceEnabled(
                ref,
                orion: _source == HomeSource.orion ? true : null,
                fdroid: _source == HomeSource.fdroid ? true : null,
              );
            },
          ),
          const SizedBox(height: 110),
        ],
      ),
    );
  }

  /// Shared source switch so the disabled view and the main feed show the same control in the
  /// same place.
  Widget _sourceBar(
    List<AppModel> apps,
    Map<HomeSource, int> counts, {
    required bool orionOn,
    required bool fdOn,
  }) {
    return HomeSourceBar(
      selected: _source,
      counts: {
        HomeSource.darkstore: apps.length,
        ...counts,
      },
      enabled: {
        HomeSource.orion: orionOn,
        HomeSource.fdroid: fdOn,
      },
      onChanged: _pickSource,
    );
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(appsProvider);
    final bannersAsync = ref.watch(bannersProvider);
    // Remote switches and the suggestion rows (admin panel -> Home layout / Suggestions)
    final layout = ref.watch(homeLayoutProvider).valueOrNull ?? const HomeLayout();
    final reco = ref.watch(recommendConfigProvider).valueOrNull ?? const RecommendConfig();
    final forYou = ref.watch(forYouProvider);
    final because = ref.watch(becauseProvider);
    final trending = ref.watch(trendingProvider);
    final shownIds = {for (final s in forYou) s.app.id};
    final List<Suggestion> becauseItems = because == null
        ? const <Suggestion>[]
        : because.items.where((s) => !shownIds.contains(s.app.id)).toList();
    final trendingItems = trending.where((s) => !shownIds.contains(s.app.id)).toList();
    // The big catalogues (F-Droid, Orion) live in the catalogue worker isolate: Home
    // only receives the small slice it shows (category chips, shelves, bundles,
    // Orion sections). Until that arrives, DarkStore's own content is already on screen.
    // Each category has its own provider instance (it starts empty). Remember the last answer per
    // category so switching back is instant and the shelves never vanish while it reloads.
    final orionOn = ref.watch(orionEnabledProvider);
    final fdOn = ref.watch(fdroidEnabledProvider);
    // One feed per (category, source). The worker only ever sends back apps from
    // that source, so each section of Home is genuinely separate.
    final feedKey = (category: _category, source: _source.code);
    // Watch only the feed's fingerprint: a background refresh that brings the same content (or a
    // loading flicker of the provider) does not rebuild Home. The data itself is read, not watched.
    ref.watch(homeFeedProvider(feedKey).select((a) => a.valueOrNull?.signature));
    final fresh = ref.read(homeFeedProvider(feedKey)).valueOrNull;
    final cacheKey = '${feedKey.category}|${feedKey.source}';
    if (fresh != null) _feedCache[cacheKey] = fresh;
    final feed = fresh ?? _feedCache[cacheKey];
    final sourceDisabled = (_source == HomeSource.orion && !orionOn) ||
        (_source == HomeSource.fdroid && !fdOn);
    // No "loading" box anywhere: the catalogue grows silently. A quiet placeholder appears only
    // when the selected source is on, nothing is cached yet, and the wait is longer than half a second.
    final waitingForSources =
        feed == null && !_source.isStore && (_source == HomeSource.orion ? orionOn : fdOn);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: appsAsync.when(
            loading: () => const HomeSkeleton(),
            error: (e, _) => ErrorView.from(
              e,
              onRetry: () => ref.invalidate(appsProvider),
            ),
            data: (apps) {
              // A source that is switched off gets a clear explanation and a
              // one-tap way to enable it, instead of an empty, confusing feed.
              if (sourceDisabled) {
                return _disabledView(context, ref, apps,
                    orionOn: orionOn, fdOn: fdOn);
              }
              final cats = feed?.labels ?? const ['All'];
              final categoryCounts = feed?.counts ?? <String, int>{'all': apps.length};

              final filtered = _category == 'All'
                  ? apps
                  : apps.where((a) => _category.toLowerCase() == 'games'
                      ? isGameCategory(a.category)
                      : a.category.toLowerCase() == _category.toLowerCase()).toList();
              final popular = filtered.where((a) => a.isPopular).toList();
              final featured = filtered.where((a) => a.isFeatured).toList();
              final recent = filtered.where((a) => a.isRecent).toList();
              final upcoming = filtered.where((a) => a.isUpcoming).toList();
              // DarkStore's own newest apps (by the date they were added; when no date
              // is available yet, the ones flagged "recent")
              final dsOnly = filtered
                  .where((a) => !a.isFdroid && !a.isOrion && !a.isUpcoming && a.isPublic)
                  .toList();
              final dated = dsOnly.where((a) => a.addedAt > 0).toList()
                ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
              final newest = dated.length >= 2
                  ? dated
                  : dsOnly.where((a) => a.isRecent).toList();
              final recommended =
                  featured.isNotEmpty ? featured : popular.take(8).toList();
              // Every public DarkStore app of the picked category, in the picked order
              final storeList = [...dsOnly];
              int byName(AppModel a, AppModel b) =>
                  a.name.toLowerCase().compareTo(b.name.toLowerCase());
              switch (_dsSort) {
                case 1:
                  storeList.sort((a, b) {
                    final r = b.rating.compareTo(a.rating);
                    return r != 0 ? r : byName(a, b);
                  });
                  break;
                case 2:
                  storeList.sort(byName);
                  break;
                default:
                  storeList.sort((a, b) {
                    final r = b.addedAt.compareTo(a.addedAt);
                    return r != 0 ? r : byName(a, b);
                  });
              }

              return FeedFade(
                hidden: feedHidden,
                child: CustomScrollView(
                controller: feedScroll,
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                cacheExtent: PerfSettings.listExtent(600),
                slivers: [
                  // Header + search bar are ONE floating block, so they hide and
                  // return together (two separate ones overlapped each other).
                  SliverFloatingBox(
                    extent: SliverStoreHeader.extent + 70,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StoreHeader(
                          onNotifications: () => context.push('/notifications'),
                          onSettings: () => context.push('/settings'),
                          onProfile: () => context.go('/profile'),
                        ),
                        StoreSearchBar(
                          hint: ref.tr('search_hint'),
                          onTap: () => context.push('/search'),
                        ),
                      ],
                    ),
                  ),
                  const SliverToBoxAdapter(child: AnnounceStrip()),
                  // Main banner: same card style as the Orion hero. A banner that
                  // points to an app becomes a featured-app card; picture banners
                  // keep the admin image in the same shape.
                  SliverToBoxAdapter(
                    child: bannersAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: OrionSkeleton(height: 176, radius: 28),
                      ),
                      error: (e, _) => HomeHeroBanner(
                          banners: const [],
                          darkApps: apps,
                          fallback: const _HeroFallback()),
                      data: (items) => HomeHeroBanner(
                          banners: items,
                          darkApps: apps,
                          fallback: const _HeroFallback()),
                    ),
                  ),
                  // Browse by data source: DarkStore, Orion or F-Droid.
                  SliverToBoxAdapter(
                    child: _sourceBar(
                      apps,
                      {
                        HomeSource.orion: feed?.orionCount ?? 0,
                        HomeSource.fdroid: feed?.fdCount ?? 0,
                      },
                      orionOn: orionOn,
                      fdOn: fdOn,
                    ),
                  ),
                  // Updates from every source (DarkStore, Orion, F-Droid).
                  const SliverToBoxAdapter(child: UpdatesDeck()),
                  // Use Orion's own animated scalloped category controls.
                  SliverToBoxAdapter(
                    child: OrionCategories(
                      collection: OrionCollection(
                        id: 'darkstore-home-categories',
                        title: 'Explore categories',
                        subtitle: 'Browse apps by what you need',
                        type: OrionCollectionType.categoryCards,
                        categoryCards: [
                          for (final category in cats)
                            OrionCategoryCard(
                              id: category.toLowerCase().replaceAll(' ', '-'),
                              label: category,
                              icon: _categoryIconFa(category),
                              count: categoryCounts[category.toLowerCase()] ?? 0,
                              accent: _categoryAccent(category),
                              gradient: const [],
                            ),
                        ],
                      ),
                      onPick: (category) async {
                        if (category == _category) return;
                        // Scroll up FIRST, then swap the content: changing the list height while
                        // the scroll position is animating made the page jump and flicker.
                        if (feedScroll.hasClients && feedScroll.offset > 8) {
                          await feedScroll.animateTo(0,
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic);
                          if (!mounted) return;
                        }
                        setState(() {
                          _category = category;
                          _catEpoch++;
                        });
                      },
                    ),
                  ),
                  // ── DarkStore section ──────────────────────────────────────────────
                  if (_source.isStore)
                    const SliverToBoxAdapter(
                      child: SourceSectionHeader(source: HomeSource.darkstore),
                    ),
                  if (_source.isStore &&
                      _category == 'All' &&
                      layout.show('collections'))
                    const SliverToBoxAdapter(child: CollectionStrip()),
                  if (_source.isStore && layout.show('saved'))
                    SliverToBoxAdapter(child: _SavedShelf(epoch: _catEpoch)),
                  if (_source.isStore &&
                      layout.show('newArrivals') &&
                      newest.length >= 2)
                    SliverToBoxAdapter(
                      child: Reveal(
                        id: 'home-new-arrivals-$_catEpoch',
                        index: 0,
                        child: NewArrivals(apps: newest.take(10).toList(), all: newest),
                      ),
                    ),
                  // Suggestions made on this phone from what the person has, saved and opened
                  if (_source.isStore && _category == 'All' && forYou.isNotEmpty)
                    SliverToBoxAdapter(
                      child: SuggestionShelf(
                        title: reco.forYouTitle.isNotEmpty ? reco.forYouTitle : ref.tr('rec_for_you'),
                        items: forYou,
                        from: 'foryou',
                      ),
                    ),
                  if (_source.isStore &&
                      _category == 'All' &&
                      because != null &&
                      becauseItems.length >= 3)
                    SliverToBoxAdapter(
                      child: SuggestionShelf(
                        title: reco.becauseTitle.isNotEmpty
                            ? reco.becauseTitle.replaceAll('{app}', because.seed.name)
                            : ref.tr('rec_because_${because.kind}', [because.seed.name]),
                        items: becauseItems,
                        from: 'because',
                        showReason: false,
                      ),
                    ),
                  if (_source.isStore &&
                      layout.show('recommended') &&
                      recommended.isNotEmpty) ...[
                    SliverToBoxAdapter(
                        child: SectionTitle(layout.title('recommended', ref.tr('sec_recommended')))),
                    _hList(recommended, from: 'recommended'),
                  ],
                  if (_source.isStore &&
                      layout.show('popular') &&
                      popular.isNotEmpty) ...[
                    SliverToBoxAdapter(child: SectionTitle(layout.title('popular', ref.tr('sec_popular')))),
                    _hList(popular.take(12).toList(), showRating: true, from: 'popular'),
                  ],
                  if (_source.isStore &&
                      _category == 'All' &&
                      trendingItems.length >= 3)
                    SliverToBoxAdapter(
                      child: SuggestionShelf(
                        title: reco.trendingTitle.isNotEmpty ? reco.trendingTitle : ref.tr('rec_trending'),
                        items: trendingItems,
                        from: 'trending',
                      ),
                    ),
                  if (_source.isStore &&
                      layout.show('upcoming') &&
                      upcoming.isNotEmpty) ...[
                    SliverToBoxAdapter(child: SectionTitle(layout.title('upcoming', 'Coming soon'))),
                    _hList(upcoming.take(12).toList(), from: 'upcoming'),
                  ],
                  if (_source.isStore &&
                      layout.show('free') &&
                      recent.isNotEmpty) ...[
                    SliverToBoxAdapter(child: SectionTitle(layout.title('free', ref.tr('sec_free')))),
                    _hList(recent.take(12).toList(), from: 'recent'),
                  ],
                  // ── All DarkStore apps (the end of the DarkStore page) ───────────────
                  if (_source.isStore) ...[
                    SliverToBoxAdapter(
                      child: SectionTitle(_category == 'All'
                          ? 'All apps · ${storeList.length}'
                          : '$_category · ${storeList.length}'),
                    ),
                    SliverToBoxAdapter(
                      child: DsSortBar(
                        selected: _dsSort,
                        onChanged: (v) => setState(() => _dsSort = v),
                      ),
                    ),
                    if (storeList.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                          child: Text(
                            'No DarkStore apps in this category yet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Pal.sub, fontSize: 13),
                          ),
                        ),
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) {
                            final app = storeList[i];
                            final hero = 'all-${app.id}';
                            return Reveal(
                              id: 'ds-row-$_catEpoch-$_dsSort-${app.id}',
                              index: i,
                              child: DsAppRow(
                                app: app,
                                heroTag: hero,
                                onTap: () => context.push('/app/${app.id}', extra: hero),
                              ),
                            );
                          },
                          childCount: storeList.length,
                          addAutomaticKeepAlives: false,
                          findChildIndexCallback: (k) {
                            if (k is ValueKey<String>) {
                              final j = storeList.indexWhere(
                                  (a) => 'reveal|ds-row-$_catEpoch-$_dsSort-${a.id}' == k.value);
                              return j < 0 ? null : j;
                            }
                            return null;
                          },
                        ),
                      ),
                  ],
                  // ── Orion section ──────────────────────────────────────────────────
                  if (_source.isOrion &&
                      feed != null &&
                      _category == 'All' &&
                      feed.orion.isNotEmpty)
                    const SliverToBoxAdapter(
                      child: SourceSectionHeader(source: HomeSource.orion),
                    ),
                  if (_source.isOrion && feed != null && _category == 'All')
                    ..._orionSections(context, ref, feed.orion),
                  // ── Catalogue shelves (scoped to the selected source) ────────────
                  if (!_source.isStore && feed != null && feed.shelves.isNotEmpty) ...[
                    if (_source == HomeSource.fdroid)
                      const SliverToBoxAdapter(
                        child: SourceSectionHeader(source: HomeSource.fdroid),
                      ),
                    // One lazy list: only the shelves near the screen are built (before, every
                    // shelf of a 5,000-app catalogue was built at once, which froze the app).
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => CategoryShelf(
                          key: ValueKey('shelf-${feed.shelves[i].id}'),
                          data: feed.shelves[i],
                          index: i,
                          revealId: 'home-shelf-$_catEpoch-${feed.shelves[i].id}',
                        ),
                        childCount: feed.shelves.length,
                        addAutomaticKeepAlives: false,
                        findChildIndexCallback: (k) {
                          if (k is ValueKey<String>) {
                            final j = feed.shelves.indexWhere((s) => 'shelf-${s.id}' == k.value);
                            return j < 0 ? null : j;
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                  // first run only (nothing cached yet): a quiet placeholder that fades in late
                  if (waitingForSources)
                    const SliverToBoxAdapter(child: DeferredShelfSkeleton()),
                  const SliverToBoxAdapter(child: SizedBox(height: 110)),
                ],
              ));
            },
          ),
        ),
      ),
    );
  }


  String _categoryAccent(String category) {
    switch (category.toLowerCase()) {
      case 'all': return '#607DB7';
      case 'games': return '#8B5BC7';
      case 'utilities': return '#159A91';
      case 'tools': return '#D47A38';
      case 'entertainment': return '#D6537B';
      case 'education': return '#4779B8';
      case 'communication': return '#299AAB';
      case 'development': return '#6874C8';
      case 'music & audio': return '#A75CC4';
      case 'graphics': return '#C16A9B';
      case 'internet': return '#328DAF';
      case 'science': return '#269C85';
      case 'security': return '#4C779A';
      default: return '#527D9B';
    }
  }

  String _categoryIconFa(String category) {
    switch (category.toLowerCase()) {
      case 'all': return 'fa-layer-group';
      case 'games': return 'fa-dragon';
      case 'utilities': return 'fa-wand-magic-sparkles';
      case 'tools': return 'fa-toolbox';
      case 'entertainment': return 'fa-film';
      case 'education': return 'fa-book-open';
      case 'communication': return 'fa-comments';
      case 'development': return 'fa-code';
      case 'music & audio': return 'fa-headphones';
      case 'graphics': return 'fa-photo-film';
      case 'internet': return 'fa-rocket';
      case 'science': return 'fa-bolt';
      case 'security': return 'fa-user-shield';
      default: return 'fa-layer-group';
    }
  }

  /// Orion storefront sections (hero, lanes, ranked, categories, bundles)
  /// rendered inline in Dark Store — no separate entry card or curated list.
  List<Widget> _orionSections(
      BuildContext context, WidgetRef ref, List<OrionCollection> cols) {
    final items = <Widget>[];
    var i = 0;
    for (final c in cols) {
      final w = _orionCollectionWidget(context, ref, c);
      if (w != null) {
        items.add(KeyedSubtree(
          key: ValueKey('orion-${c.id}'),
          child: Reveal(id: 'home-orion-$_catEpoch-${c.id}', index: i++, child: w),
        ));
      }
    }
    if (items.isEmpty) return const [];
    // lazy: sections far below the screen are not built until you scroll near them
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, k) => items[k],
          childCount: items.length,
          addAutomaticKeepAlives: false,
        ),
      ),
    ];
  }

  Widget? _orionCollectionWidget(
    BuildContext context,
    WidgetRef ref,
    OrionCollection c,
  ) {
    switch (c.type) {
      case OrionCollectionType.hero:
        return OrionHero(collection: c);
      case OrionCollectionType.bundle:
        return OrionSpotlight(collection: c);
      case OrionCollectionType.categoryCards:
        return OrionCategories(
          collection: c,
          onPick: (category) => context.push(
            '/orion?category=${Uri.encodeQueryComponent(category)}'),
        );
      case OrionCollectionType.recommendationBundles:
        return null; // replaced by the all-source bundles above
      case OrionCollectionType.ranked:
        return OrionRanked(collection: c);
      case OrionCollectionType.sortedGrid:
        return null;
      case OrionCollectionType.swimlane:
        return c.id == 'recommended_daily'
            ? OrionRecommended(collection: c)
            : OrionSwimlane(
                collection: c,
                onFilter: (category) => context.push(
                    '/orion?category=${Uri.encodeQueryComponent(category)}'),
              );
    }
  }

  Widget _hList(List<AppModel> apps, {bool showRating = false, String from = 'horizontal'}) {
    // shelves rise in one after another, again after every category change
    const order = ['recommended', 'popular', 'upcoming', 'recent'];
    final slot = order.indexOf(from).clamp(0, 3);
    return SliverToBoxAdapter(
      child: Reveal(
        id: 'home-shelf-$_catEpoch-$from',
        index: slot,
        child: SizedBox(
          height: (ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig())
              .shelfHeight(MediaQuery.textScalerOf(context).scale(1)),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(400),
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: apps.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final app = apps[i];
              return RepaintBoundary(
                child: AppTileCard(
                  name: app.name,
                  logo: app.logo,
                  subtitle: app.sizeLabel.isNotEmpty ? app.sizeLabel : app.category,
                  rating: showRating ? app.rating : null,
                  tag: AppBoxConfig.tagFor(app),
                  heroTag: '$from-${app.id}',
                  onTap: () => context.push('/app/${app.id}', extra: '$from-${app.id}'),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner();
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF4DB8D4), Color(0xFF7EBAE8), Color(0xFFA8C8F0)],
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'DARK STORE',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 22,
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Your Apps. Your Choice.\nNo Limits.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ListAppCard extends StatelessWidget {
  final AppModel app;
  final VoidCallback onTap;
  const _ListAppCard({required this.app, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(18),
      elevation: 0,
      shadowColor: Colors.black12,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Hero(
                tag: 'darkstore-app-${app.id}',
                child: Material(
                  color: Colors.transparent,
                  child: AppIcon(url: app.logo, size: 54, radius: 14, name: app.name),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: Pal.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    DeveloperNameText(
                      app,
                      style: TextStyle(fontSize: 12, color: Pal.sub),
                    ),
                    const SizedBox(height: 4),
                    Wrap(spacing: 7, runSpacing: 3, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(app.isFdroid ? 'F-DROID' : (app.isOrion ? 'ORION' : 'DARKSTORE'),
                        style: TextStyle(color: (app.isFdroid || app.isOrion) ? Pal.sub : Pal.accent,
                          fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .45)),
                      if (app.category.isNotEmpty)
                        Text(app.category, style: TextStyle(color: Pal.sub, fontSize: 10)),
                      if (app.version.isNotEmpty)
                        Text('v${app.version}', style: TextStyle(color: Pal.sub, fontSize: 10)),
                      if (app.sizeLabel.isNotEmpty)
                        Text(app.sizeLabel, style: TextStyle(color: Pal.sub, fontSize: 10)),
                    ]),
                    if (app.rating > 0) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            app.rating.toStringAsFixed(1),
                            style: const TextStyle(fontSize: 11),
                          ),
                          const Icon(Icons.star_rounded,
                              size: 13, color: Color(0xFFFFB800)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              WishlistButton(app.id),
            ],
          ),
        ),
      ),
    );
  }
}

/// Same look as the old fallback banner, kept private to Home.
class _HeroFallback extends StatelessWidget {
  const _HeroFallback();
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: _HeroBanner(),
      );
}

/// "Saved for later" shelf; watches the wishlist itself so a heart tap does
/// not rebuild the whole Home.
class _SavedShelf extends ConsumerWidget {
  final int epoch;
  const _SavedShelf({required this.epoch});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(wishlistProvider);
    if (ids.isEmpty) return const SizedBox.shrink();
    final apps = ref.watch(savedAppsProvider(ids)).valueOrNull ?? const <AppModel>[];
    if (apps.isEmpty) return const SizedBox.shrink();
    return CategoryShelf(
      data: ShelfData('saved', 'Saved for later', apps.take(12).toList(), apps),
      revealId: 'home-saved-$epoch',
    );
  }
}
