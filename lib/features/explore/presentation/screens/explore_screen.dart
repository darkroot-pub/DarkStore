import '../../../../core/utils/game_categories.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../widgets/developer_name_text.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../data/datasources/fdroid_datasource.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../core/utils/providers.dart';
import '../../../../widgets/app_icon.dart';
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
  late final PageController _page = PageController(viewportFraction: 0.9);

  @override
  void initState() {
    super.initState();
    initFeedScroll(0);
  }

  @override
  void dispose() {
    _page.dispose();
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
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(
              message: '$e',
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

              return FeedFade(
                hidden: feedHidden,
                child: CustomScrollView(
                controller: feedScroll,
                physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics()),
                cacheExtent: 600,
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
                      child: EmptyView(message: tr('g_none')),
                    )
                  else ...[
                    if (heroList.isNotEmpty)
                      SliverToBoxAdapter(child: _hero(heroList)),
                    SliverToBoxAdapter(child: _chips()),
                    if (genres.length > 1)
                      SliverToBoxAdapter(child: _genreChips(genres)),
                    // Shelves per genre (DarkStore, then Orion, then F-Droid).
                    ...() {
                      final shelves = genreAll
                          ? buildCategoryShelves(
                              ds: shown,
                              orion: orionG,
                              fd: fdShownList,
                              mergeGames: false,
                              minApps: 3,
                              maxShelves: 18)
                          : buildSourceShelves(_genre,
                              ds: shown, orion: orionG, fd: fdShownList);
                      return [
                        for (var i = 0; i < shelves.length; i++)
                          SliverToBoxAdapter(
                            child: CategoryShelf(
                              data: shelves[i],
                              index: i,
                              revealId:
                                  'games-shelf-${_sort.name}-${shelves[i].id}',
                            ),
                          ),
                        if (shelves.isEmpty && !fdLoading)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: Text('No games here yet.')),
                            ),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 110)),
                      ];
                    }(),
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
      padding: const EdgeInsets.fromLTRB(18, 16, 10, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref.tr('nav_Games'),
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: Pal.ink,
                        letterSpacing: -0.5)),
                if (count > 0)
                  Text('$count game${count == 1 ? '' : 's'} to play',
                      style: TextStyle(color: Pal.sub, fontSize: 13)),
              ],
            ),
          ),
          IconButton(tooltip: 'Search', 
            onPressed: () => context.push('/search'),
            icon: Icon(Icons.search_rounded, color: Pal.ink, size: 26),
          ),
        ],
      ),
    );
  }

  Widget _hero(List<AppModel> list) {
    return SizedBox(
      height: 196,
      child: PageView.builder(
        controller: _page,
        itemCount: list.length,
        padEnds: true,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: _HeroCard(game: list[i]),
        ),
      ),
    );
  }

  Widget _genreChips(List<String> genres) {
    final all = ['All', ...genres];
    return SizedBox(
      height: 44,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
        itemCount: all.length,
        itemBuilder: (_, i) {
          final c = all[i];
          final sel = (_genre == c) || (c == 'All' && !genres.contains(_genre));
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(c == 'All' ? tr('g_all') : c),
              selected: sel,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              selectedColor: Pal.accent.withOpacity(0.16),
              backgroundColor: Pal.surface,
              side: BorderSide(color: sel ? Pal.accent : Pal.line),
              labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: sel ? Pal.accent : Pal.sub),
              onSelected: (_) => setState(() => _genre = c),
            ),
          );
        },
      ),
    );
  }

  Widget _chips() {
    Widget chip(String label, IconData icon, _GameSort v) {
      final sel = _sort == v;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          avatar: Icon(icon, size: 16, color: sel ? Colors.white : Pal.sub),
          label: Text(label),
          selected: sel,
          showCheckmark: false,
          selectedColor: Pal.accent,
          backgroundColor: Pal.surface,
          side: BorderSide(color: sel ? Pal.accent : Pal.line),
          labelStyle: TextStyle(
              color: sel ? Colors.white : Pal.ink,
              fontWeight: FontWeight.w700,
              fontSize: 13),
          onSelected: (_) => setState(() {
            _sort = v;
          }),
        ),
      );
    }

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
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

class _HeroCard extends StatelessWidget {
  final AppModel game;
  const _HeroCard({required this.game});

  @override
  Widget build(BuildContext context) {
    final bg = game.screenshots.isNotEmpty ? game.screenshots.first : game.logo;
    return Tappable(
      radius: BorderRadius.circular(24),
      onTap: () => context.push('/app/${game.id}'),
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
                    Colors.black.withOpacity(0.05),
                    Colors.black.withOpacity(0.78),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Row(
                children: [
                  AppIcon(url: game.logo, size: 58, radius: 14),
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
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            if (game.rating > 0) ...[
                              const Icon(Icons.star_rounded,
                                  size: 15, color: Color(0xFFFFB800)),
                              const SizedBox(width: 3),
                              Text(game.rating.toStringAsFixed(1),
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 12.5)),
                              const SizedBox(width: 8),
                            ],
                            if (game.sizeLabel.isNotEmpty)
                              Text(game.sizeLabel,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 12.5)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Pal.accent,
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
    );
  }
}

class _GameRow extends StatelessWidget {
  final AppModel game;
  final int? rank;
  const _GameRow({required this.game, this.rank});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => context.push('/app/${game.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (rank != null)
                SizedBox(
                  width: 26,
                  child: Text('$rank',
                      style: TextStyle(
                          color: rank! <= 3 ? Pal.gold : Pal.mute,
                          fontWeight: FontWeight.w900,
                          fontSize: 16)),
                ),
              AppIcon(url: game.logo, size: 60, radius: 15),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(game.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: Pal.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
                    const SizedBox(height: 2),
                    DeveloperNameText(
                      game,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.sub, fontSize: 12.5),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (game.rating > 0) ...[
                          const Icon(Icons.star_rounded,
                              size: 14, color: Color(0xFFFFB800)),
                          const SizedBox(width: 2),
                          Text(game.rating.toStringAsFixed(1),
                              style: TextStyle(color: Pal.sub, fontSize: 12)),
                          const SizedBox(width: 10),
                        ],
                        if (game.sizeLabel.isNotEmpty)
                          Text(game.sizeLabel,
                              style: TextStyle(color: Pal.mute, fontSize: 12)),
                        if (game.isUpcoming) ...[
                          const SizedBox(width: 10),
                          const Text('Coming soon',
                              style: TextStyle(
                                  color: Color(0xFF9C27B0),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12)),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: Pal.accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(game.isUpcoming ? tr('g_view') : tr('g_get'),
                    style: TextStyle(
                        color: Pal.accent,
                        fontWeight: FontWeight.w800,
                        fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
