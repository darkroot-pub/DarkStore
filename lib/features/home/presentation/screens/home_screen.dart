import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/utils/game_categories.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../widgets/developer_name_text.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/banner_model.dart';
import '../../../fdroid/presentation/widgets/fdroid_feed.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/error_view.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../collections/presentation/widgets/collection_strip.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../orion/presentation/widgets/orion_sections.dart';
import '../../../orion/presentation/widgets/orion_motion.dart';
import '../../../orion/state/orion_state.dart';
import '../../../../widgets/category_shelves.dart';
import '../../../../widgets/app_bundles.dart';
import '../../../../widgets/home_banners.dart';
import '../../../../widgets/home_skeleton.dart';
import '../../../../widgets/catalog_load_banner.dart';
import '../../../../widgets/updates_deck.dart';
import '../../../../core/state/wishlist_providers.dart';
import '../../../../widgets/wishlist_button.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with FeedScroll<HomeScreen> {
  String _category = 'All';

  /// Bumped on every category pick; list rows and shelves get new reveal ids,
  /// so their entrance animation replays each time instead of only once.
  int _catEpoch = 0;
  /// "Top in <category>" shelves, rebuilt only when the sources change.
  List<ShelfData> _shelves = const [];
  Timer? _shelfTimer;
  int _shelfGen = 0;
  bool _shelvesBusy = true;
  List<AppModel>? _srcApps, _srcFd, _srcOrion;
  String _srcCategory = '';
  List<AppModel> _darkMemo = const [];
  List<AppModel> _orionMemo = const [];
  List<AppModel> _fdMemo = const [];
  // Cache category aggregation too: the F-Droid catalogue can contain
  // thousands of entries and download progress may rebuild the home screen.
  List<AppModel>? _categoryAppsSource;
  List<AppModel>? _categoryFdSource;
  List<AppModel>? _categoryOrionSource;
  List<AppModel> _categoryAppsMemo = const [];
  List<String> _categoryLabelsMemo = const [];
  Map<String, int> _categoryCountsMemo = const {};
  List<AppModel>? _fdFiltSrc;
  String _fdFiltCat = '';
  List<AppModel> _fdFiltMemo = const [];
  /// Curated "Recommended App Bundles" over all sources (built once per change).
  List<BundleData> _bundles = const [];

  // Keep all home-feed projections stable across unrelated Riverpod updates
  // (for example banners, wishlist, auth or notification changes).
  List<AppModel>? _homeListSource;
  String _homeListCategory = '';
  List<AppModel> _filteredMemo = const [];
  List<AppModel> _popularMemo = const [];
  List<AppModel> _recentMemo = const [];
  List<AppModel> _upcomingMemo = const [];
  List<AppModel> _recommendedMemo = const [];

  void _refreshHomeLists(List<AppModel> apps) {
    if (identical(apps, _homeListSource) && _homeListCategory == _category) {
      return;
    }
    final category = _category.toLowerCase();
    final filtered = _category == 'All'
        ? apps
        : apps.where((a) => category == 'games'
            ? isGameCategory(a.category)
            : a.category.toLowerCase() == category).toList(growable: false);
    final popular = filtered.where((a) => a.isPopular).toList(growable: false);
    final featured = filtered.where((a) => a.isFeatured).toList(growable: false);
    _filteredMemo = filtered;
    _popularMemo = popular;
    _recentMemo = filtered.where((a) => a.isRecent).toList(growable: false);
    _upcomingMemo = filtered.where((a) => a.isUpcoming).toList(growable: false);
    _recommendedMemo = featured.isNotEmpty
        ? featured
        : popular.take(8).toList(growable: false);
    _homeListSource = apps;
    _homeListCategory = _category;
  }

  @override
  void initState() {
    super.initState();
    initFeedScroll(1);
  }

  /// Builds the category shelves + bundles ~0.35 s after the sources stop
  /// changing, in chunks that hand the UI thread back between steps.
  void _scheduleShelves(String category, List<AppModel> ds,
      List<AppModel> orion, List<AppModel> fd) {
    _shelfTimer?.cancel();
    final gen = ++_shelfGen;
    _shelfTimer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted || gen != _shelfGen) return;
      List<ShelfData> shelves;
      var bundles = const <BundleData>[];
      if (category == 'All') {
        final cats =
            await buildCategoryShelvesAsync(ds: ds, orion: orion, fd: fd);
        if (!mounted || gen != _shelfGen) return;
        final themed =
            await buildThemedShelvesAsync(ds: ds, orion: orion, fd: fd);
        if (!mounted || gen != _shelfGen) return;
        shelves = mixShelves(cats, themed);
        bundles = await buildBundlesAsync(ds: ds, orion: orion, fd: fd);
      } else {
        shelves = buildSourceShelves(category, ds: ds, orion: orion, fd: fd);
      }
      if (!mounted || gen != _shelfGen) return;
      setState(() {
        _shelves = shelves;
        _bundles = bundles;
        _shelvesBusy = false;
      });
    });
  }

  @override
  void dispose() {
    _shelfTimer?.cancel();
    disposeFeedScroll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(appsProvider);
    final bannersAsync = ref.watch(bannersProvider);
    final fdApps = ref.watch(fdroidOtherProvider);
    final orionAsync = ref.watch(orionAppsProvider);
    final orionAll = orionAsync.valueOrNull ?? const <AppModel>[];
    final fdAsync = ref.watch(fdroidAppsProvider);
    // "first load": nothing to show yet (a silent refresh over an old copy is not loading)
    final fdLoading = fdAsync.isLoading && !fdAsync.hasValue;
    final sourcesLoading = (orionAsync.isLoading && !orionAsync.hasValue) || fdLoading;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: appsAsync.when(
            loading: () => const HomeSkeleton(),
            error: (e, _) => ErrorView(
              message: e.toString(),
              onRetry: () => ref.invalidate(appsProvider),
            ),
            data: (apps) {
              // Build the category catalogue from both sources. Orion's native
              // implementation derives category chips from actual catalogue counts
              // (not zero placeholders), sorts the most useful categories first,
              // and keeps game genres grouped under one Games category.
              if (!identical(apps, _categoryAppsSource) ||
                  !identical(fdApps, _categoryFdSource) ||
                  !identical(orionAll, _categoryOrionSource)) {
                final categoryAppsById = <String, AppModel>{};
                for (final app in apps) {
                  categoryAppsById.putIfAbsent(app.id, () => app);
                }
                for (final app in orionAll) {
                  categoryAppsById.putIfAbsent(app.id, () => app);
                }
                for (final app in fdApps) {
                  categoryAppsById.putIfAbsent(app.id, () => app);
                }
                _categoryAppsMemo = categoryAppsById.values.toList(growable: false);
                final counts = <String, int>{};
                final labels = <String>['All'];
                final seen = <String>{'all'};
                for (final app in _categoryAppsMemo) {
                  final category = app.category.trim();
                  final key = category.toLowerCase();
                  if (key.isNotEmpty) counts[key] = (counts[key] ?? 0) + 1;
                  if (category.isNotEmpty && !isGameGenre(category) && seen.add(key)) {
                    labels.add(category);
                  }
                }
                counts['all'] = _categoryAppsMemo.length;
                counts['games'] = _categoryAppsMemo
                    .where((a) => isGameCategory(a.category)).length;
                if (counts['games']! > 0 && seen.add('games')) labels.add('Games');
                // Orion's homepageCategoryCards ranks category cards by the
                // number of matching apps, then alphabetically for stable ties.
                labels.sort((a, b) {
                  if (a.toLowerCase() == 'all') return -1;
                  if (b.toLowerCase() == 'all') return 1;
                  final byCount = (counts[b.toLowerCase()] ?? 0)
                      .compareTo(counts[a.toLowerCase()] ?? 0);
                  return byCount != 0
                      ? byCount
                      : a.toLowerCase().compareTo(b.toLowerCase());
                });
                _categoryCountsMemo = counts;
                _categoryLabelsMemo = labels;
                _categoryAppsSource = apps;
                _categoryFdSource = fdApps;
                _categoryOrionSource = orionAll;
              }
              final cats = _categoryLabelsMemo;
              final categoryCounts = _categoryCountsMemo;

              _refreshHomeLists(apps);
              final filtered = _filteredMemo;
              if (!identical(fdApps, _fdFiltSrc) || _fdFiltCat != _category) {
                final want = _category.toLowerCase();
                _fdFiltMemo = _category == 'All'
                    ? fdApps
                    : fdApps.where((a) => want == 'games'
                        ? isGameCategory(a.category)
                        : a.category.toLowerCase() == want).toList();
                _fdFiltSrc = fdApps;
                _fdFiltCat = _category;
              }
              final fdFiltered = _fdFiltMemo;

              // Three independent, de-duplicated sources, DarkStore first.
              if (!identical(apps, _srcApps) ||
                  !identical(fdFiltered, _srcFd) ||
                  !identical(orionAll, _srcOrion) ||
                  _srcCategory != _category) {
                List<AppModel> uniq(Iterable<AppModel> l) {
                  final m = <String, AppModel>{};
                  for (final a in l) {
                    m.putIfAbsent(a.id, () => a);
                  }
                  return m.values.toList(growable: false);
                }
                bool inCat(AppModel a) => _category == 'All'
                    ? true
                    : (_category.toLowerCase() == 'games'
                        ? isGameCategory(a.category)
                        : a.category.toLowerCase() == _category.toLowerCase());
                _darkMemo = uniq(filtered.where((a) => !a.isFdroid && !a.isOrion));
                _orionMemo = uniq(orionAll.where(inCat));
                _fdMemo = uniq([
                  ...filtered.where((a) => a.isFdroid),
                  ...fdFiltered,
                ]);
                if (_srcCategory != _category) {
                  _shelves = const [];
                  _bundles = const [];
                  _shelvesBusy = true;
                }
                _srcApps = apps;
                _srcFd = fdFiltered;
                _srcOrion = orionAll;
                _srcCategory = _category;
                // Shelves and bundles are heavy (thousands of apps): they are built
                // in small slices AFTER the data has settled, never inside a frame.
                _scheduleShelves(_category, _darkMemo, _orionMemo, _fdMemo);
              }
              final popular = _popularMemo;
              final recent = _recentMemo;
              final upcoming = _upcomingMemo;
              final recommended = _recommendedMemo;

              return FeedFade(
                hidden: feedHidden,
                child: CustomScrollView(
                controller: feedScroll,
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                cacheExtent: 280,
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
                  const SliverToBoxAdapter(child: CatalogLoadBanner()),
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
                      onPick: (category) {
                        setState(() {
                          _category = category;
                          _catEpoch++;
                        });

                        if (feedScroll.hasClients) {
                          feedScroll.animateTo(0,
                            duration: const Duration(milliseconds: 360),
                            curve: Curves.easeOutCubic);
                        }
                      },
                    ),
                  ),
                  if (_category == 'All')
                    const SliverToBoxAdapter(child: CollectionStrip()),
                  SliverToBoxAdapter(child: _SavedShelf(epoch: _catEpoch)),
                  if (recommended.isNotEmpty) ...[
                    SliverToBoxAdapter(
                        child: SectionTitle(ref.tr('sec_recommended'))),
                    _hList(recommended, from: 'recommended'),
                  ],
                  if (popular.isNotEmpty) ...[
                    SliverToBoxAdapter(child: SectionTitle(ref.tr('sec_popular'))),
                    _hList(popular.take(12).toList(), showRating: true, from: 'popular'),
                  ],
                  if (upcoming.isNotEmpty) ...[
                    const SliverToBoxAdapter(child: SectionTitle('Coming soon')),
                    _hList(upcoming.take(12).toList(), from: 'upcoming'),
                  ],
                  if (recent.isNotEmpty) ...[
                    SliverToBoxAdapter(child: SectionTitle(ref.tr('sec_free'))),
                    _hList(recent.take(12).toList(), from: 'recent'),
                  ],
                  // Order: DarkStore first, then bundles, Orion, then categories.
                  if (_category == 'All' && _bundles.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Reveal(
                        id: 'home-bundles-$_catEpoch',
                        child: AppBundlesSection(bundles: _bundles),
                      ),
                    ),
                  if (_category == 'All') ..._orionHomeSections(context, ref),
                  for (var i = 0; i < _shelves.length; i++)
                    SliverToBoxAdapter(
                      child: CategoryShelf(
                        data: _shelves[i],
                        index: i,
                        revealId: 'home-shelf-$_catEpoch-${_shelves[i].id}',
                      ),
                    ),
                  if (sourcesLoading ||
                      (_shelves.isEmpty &&
                          _shelvesBusy &&
                          (_darkMemo.isNotEmpty || _orionMemo.isNotEmpty || _fdMemo.isNotEmpty)))
                    const SliverToBoxAdapter(child: ShelfSkeleton()),
                  if (_shelves.isEmpty && !_shelvesBusy && _darkMemo.isEmpty && _orionMemo.isEmpty && _fdMemo.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('No apps in this category yet.')),
                      ),
                    ),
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
  List<Widget> _orionHomeSections(BuildContext context, WidgetRef ref) {
    final async = ref.watch(orionCatalogProvider);
    final cols = ref.watch(orionStorefrontProvider);

    if (async.isLoading && cols.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          ),
        ),
      ];
    }
    if (cols.isEmpty) return const [];

    final out = <Widget>[];
    var i = 0;
    for (final c in cols) {
      final w = _orionCollectionWidget(context, ref, c);
      if (w != null) {
        out.add(SliverToBoxAdapter(
          child: Reveal(id: 'home-orion-$_catEpoch-${c.id}', index: i++, child: w),
        ));
      }
    }
    return out;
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
          height: 136,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            cacheExtent: 160,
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
    final index = ref.watch(appIndexProvider);
    final apps = [
      for (final id in ids)
        if (index[id] != null) index[id]!
    ];
    if (apps.isEmpty) return const SizedBox.shrink();
    return CategoryShelf(
      data: ShelfData('saved', 'Saved for later', apps.take(12).toList(), apps),
      revealId: 'home-saved-$epoch',
    );
  }
}
