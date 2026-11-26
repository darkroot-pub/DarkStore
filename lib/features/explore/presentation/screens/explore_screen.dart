import '../../../../core/utils/game_categories.dart';
import '../../../../core/state/perf_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../navigation/app_router.dart' show ActiveBranch;
import '../../../../core/l10n/l10n.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../core/utils/providers.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/home_skeleton.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/error_view.dart';
import '../../../fdroid/presentation/widgets/fdroid_feed.dart';
import '../../../../widgets/category_shelves.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../widgets/tappable.dart';

enum _GameSort { all, popular, fresh, top }

/// Games tab: hero carousel, quick filters and a ranked list.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen>
    with FeedScroll<ExploreScreen> {
  _GameSort _sort = _GameSort.all;
  String _genre = 'All';

  // Building shelves groups + sorts thousands of games. Doing it inside build()
  // dropped frames; compute once per (sort, genre, catalogue) change instead.
  List<ShelfData> _shelves = const [];
  String _shelvesSig = '';

  void _updateShelves(
      bool genreAll, List<AppModel> ds, List<AppModel> orion, List<AppModel> fd) {
    final sig = '${_sort.name}|$_genre|$genreAll|${ds.length}|${orion.length}|${fd.length}';
    if (sig == _shelvesSig) return;
    _shelvesSig = sig;
    Future<List<ShelfData>> work() => genreAll
        ? buildCategoryShelvesAsync(
            ds: ds,
            orion: orion,
            fd: fd,
            mergeGames: false,
            minApps: 3,
            maxShelves: 18)
        : Future(() => buildSourceShelves(_genre, ds: ds, orion: orion, fd: fd));
    work().then((built) {
      if (!mounted || _shelvesSig != sig) return;
      setState(() => _shelves = built);
    });
  }

  @override
  void initState() {
    super.initState();
    initFeedScroll(0);
  }

  @override
  void dispose() {
    disposeFeedScroll();
    super.dispose();
  }

  List<AppModel> _apply(List<AppModel> games) {
    final list = List<AppModel>.of(games);
    switch (_sort) {
      case _GameSort.all:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        return list;
      case _GameSort.popular:
        final p = list.where((a) => a.isPopular).toList();
        p.sort((a, b) => b.rating.compareTo(a.rating));
        return p;
      case _GameSort.fresh:
        return list.where((a) => a.isRecent || a.isUpcoming).toList();
      case _GameSort.top:
        list.sort((a, b) => b.rating.compareTo(a.rating));
        return list.where((a) => a.rating > 0).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack builds this branch at start-up even while Home is on screen.
    // Loading ~7,000 F-Droid/Orion apps here was the main start-up freeze.
    if (!ActiveBranch.isActive(context, 0)) return const SizedBox.shrink();

    ref.watch(languageProvider);
    final appsAsync = ref.watch(appsProvider);
    final fdGames = ref.watch(fdroidGamesProvider);
    final fdLoading = ref.watch(fdroidAppsProvider).isLoading;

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
              final games = apps
                  .where((a) => isGameCategory(a.category))
                  .toList();
              final featured = (games.where((a) => a.isFeatured).toList()
                    ..sort((a, b) => b.rating.compareTo(a.rating)))
                  .take(6)
                  .toList();
              final hero = featured.isNotEmpty
                  ? featured
                  : (List<AppModel>.of(games)
                        ..sort((a, b) => b.rating.compareTo(a.rating)))
                      .take(5)
                      .toList();
              // Genres present among the games (Action Game, Puzzle Game, …).
              final orionGamesAll = (ref.watch(orionAppsProvider).valueOrNull ??
                      const <AppModel>[])
                  .where((a) => isGameCategory(a.category))
                  .toList();
              final genres = <String>{
                ...games.map((a) => a.category),
                ...orionGamesAll.map((a) => a.category),
                ...fdGames.map((a) => a.category),
              }.where((c) => c.trim().isNotEmpty).toList()
                ..sort();
              final genreAll = _genre == 'All' || !genres.contains(_genre);
              final gamesG = genreAll
                  ? games
                  : games.where((a) => a.category == _genre).toList();
              final fdG = genreAll
                  ? fdGames
                  : fdGames.where((a) => a.category == _genre).toList();
              final orionG = _sort == _GameSort.all
                  ? (genreAll
                      ? orionGamesAll
                      : orionGamesAll.where((a) => a.category == _genre).toList())
                  : const <AppModel>[];
              final shown = _apply(gamesG);
              // F-Droid games have no ratings/popularity, so they only join
              // "All" and "New & upcoming" (recently updated ones).
              final fdShownList = switch (_sort) {
                _GameSort.all => fdG,
                _GameSort.fresh => fdG.where((a) => a.isRecent).toList(),
                _ => const <AppModel>[],
              };
              final heroList = hero.isNotEmpty
                  ? hero
                  : fdGames
                      .where((a) => a.screenshots.isNotEmpty)
                      .take(5)
                      .toList();

              _updateShelves(genreAll, shown, orionG, fdShownList);

              return FeedFade(
                hidden: feedHidden,
                child: CustomScrollView(
                controller: feedScroll,
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                cacheExtent: PerfSettings.listExtent(600),
                slivers: [
                  SliverStoreHeader(
                    header: StoreHeader(
                      onNotifications: () => context.push('/notifications'),
                      onSettings: () => context.push('/settings'),
                      onProfile: () => context.go('/profile'),
                    ),
                  ),
                  SliverToBoxAdapter(
                      child: _header(games.length + fdGames.length)),
                  if (games.isEmpty && fdGames.isEmpty && !fdLoading)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyView(message: tr('g_none'), icon: Icons.sports_esports_outlined),
                    )
                  else ...[
                    if (heroList.isNotEmpty)
                      SliverToBoxAdapter(child: _hero(heroList)),
                    SliverToBoxAdapter(child: _chips()),
                    if (genres.length > 1)
                      SliverToBoxAdapter(child: _genreChips(genres)),
                    // Shelves per genre (DarkStore, then Orion, then F-Droid).
                    // Computed off build() in [_updateShelves] to avoid jank.
                    ...[
                      for (var i = 0; i < _shelves.length; i++)
                        SliverToBoxAdapter(
                          child: CategoryShelf(
                            data: _shelves[i],
                            index: i,
                            revealId:
                                'games-shelf-${_sort.name}-${_shelves[i].id}',
                          ),
                        ),
                      if (_shelves.isEmpty && !fdLoading)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Center(child: Text(ref.tr('g_none_shelves'))),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 110)),
                    ],
                  ],
                ],
              ));
            },
          ),
        ),
      ),
    );
  }

  Widget _header(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Pal.accent, Pal.accent.withOpacity(.68)],
              ),
              boxShadow: [
                BoxShadow(
                  color: Pal.accent.withOpacity(.32),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Icon(Icons.sports_esports_rounded,
                color: Colors.white, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref.tr('nav_Games'),
                    style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Pal.ink,
                        height: 1.1,
                        letterSpacing: -0.5)),
                if (count > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('$count game${count == 1 ? '' : 's'} to play',
                        style: TextStyle(color: Pal.sub, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          Material(
            color: Pal.surface,
            shape: CircleBorder(side: BorderSide(color: Pal.line)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => context.push('/search'),
              child: SizedBox(
                width: 46,
                height: 46,
                child: Tooltip(
                  message: 'Search',
                  child: Icon(Icons.search_rounded, color: Pal.ink, size: 24),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(List<AppModel> list) => _HeroCarousel(games: list);

  Widget _genreChips(List<String> genres) {
    final all = ['All', ...genres];
    return SizedBox(
      height: 56,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
        itemCount: all.length,
        itemBuilder: (_, i) {
          final c = all[i];
          final sel = (_genre == c) || (c == 'All' && !genres.contains(_genre));
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: _Pill(
              label: c == 'All' ? tr('g_all') : c,
              selected: sel,
              compact: true,
              onTap: () => setState(() => _genre = c),
            ),
          );
        },
      ),
    );
  }

  Widget _chips() {
    Widget chip(String label, IconData icon, _GameSort v) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _Pill(
            label: label,
            icon: icon,
            selected: _sort == v,
            onTap: () => setState(() => _sort = v),
          ),
        );

    return SizedBox(
      height: 68,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        children: [
          chip(tr('g_all'), Icons.sports_esports_rounded, _GameSort.all),
          chip(tr('g_popular'), Icons.local_fire_department_rounded,
              _GameSort.popular),
          chip(tr('g_new'), Icons.new_releases_rounded, _GameSort.fresh),
          chip(tr('g_top'), Icons.emoji_events_rounded, _GameSort.top),
        ],
      ),
    );
  }
}

/// Filter pill. The main row ("All / Popular / New / Top") is solid accent when selected;
/// the compact genre row is a soft tint, so the two rows read as different levels.
class _Pill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final strong = !compact;
    final bg = selected
        ? (strong ? Pal.accentFill : Pal.accent.withOpacity(.14))
        : Pal.surface;
    // white on the contrast-safe fill (4.5:1); the soft tint row uses the readable accent text
    final fg = selected ? (strong ? Colors.white : Pal.accentText) : (strong ? Pal.ink : Pal.sub);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: Mo.base,
        curve: Mo.out,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? (strong ? Pal.accentFill : Pal.accentText) : Pal.line),
          boxShadow: selected && strong
              ? [
                  BoxShadow(
                    color: Pal.accentFill.withOpacity(.32),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Hit.min), // 48dp touch target
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 15),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 17, color: fg),
                      const SizedBox(width: 6),
                    ],
                    Text(label,
                        style: TextStyle(
                            color: fg,
                            fontWeight: compact ? FontWeight.w600 : FontWeight.w700,
                            fontSize: compact ? 13 : 13.5)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Featured games: the centred card is full size, its neighbours shrink a little, and dots
/// below show where you are. Owns its controller so paging never rebuilds the whole screen.
class _HeroCarousel extends StatefulWidget {
  final List<AppModel> games;
  const _HeroCarousel({required this.games});

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  late final PageController _c = PageController(viewportFraction: 0.88);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _page() {
    try {
      if (_c.hasClients && _c.position.haveDimensions) return _c.page ?? 0;
    } catch (_) {}
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.games;
    return Column(
      children: [
        SizedBox(
          height: 208,
          child: PageView.builder(
            controller: _c,
            itemCount: list.length,
            padEnds: true,
            itemBuilder: (_, i) => AnimatedBuilder(
              animation: _c,
              builder: (context, child) {
                final d = (_page() - i).abs().clamp(0.0, 1.0).toDouble();
                return Transform.scale(scale: 1 - d * 0.06, child: child);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: _HeroCard(game: list[i]),
              ),
            ),
          ),
        ),
        if (list.length > 1)
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final cur = _page().round();
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < list.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                      width: i == cur ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == cur ? Pal.accent : Pal.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  final AppModel game;
  const _HeroCard({required this.game});

  @override
  Widget build(BuildContext context) {
    final bg = game.screenshots.isNotEmpty ? game.screenshots.first : game.logo;
    return Tappable(
      radius: BorderRadius.circular(24),
      onTap: () => context.push('/app/${game.id}'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.18),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: Pal.tint),
              if (bg.startsWith('http'))
                SmartImage(bg, fit: BoxFit.cover, px: 700),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(.22),
                      Colors.transparent,
                      Colors.black.withOpacity(.86),
                    ],
                    stops: const [0, .38, 1],
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    if (game.category.trim().isNotEmpty)
                      Flexible(child: _Glass(text: game.category)),
                    const Spacer(),
                    if (game.rating > 0)
                      _Glass(
                        text: game.rating.toStringAsFixed(1),
                        icon: Icons.star_rounded,
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 14,
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white.withOpacity(.55), width: 1.2),
                      ),
                      child: AppIcon(
                          url: game.logo, size: 56, radius: 15, name: game.name),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(game.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  height: 1.15,
                                  fontWeight: FontWeight.w800)),
                          if (game.sizeLabel.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(game.sizeLabel,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 12.5)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                      decoration: BoxDecoration(
                        color: Pal.accentFill,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(game.isUpcoming ? tr('g_soon') : tr('g_get'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small frosted label on top of a hero picture (genre, rating).
class _Glass extends StatelessWidget {
  final String text;
  final IconData? icon;
  const _Glass({required this.text, this.icon});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(.42),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(.18), width: .8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: const Color(0xFFFFC83D)),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
