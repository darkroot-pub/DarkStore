import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/orion/orion_catalog.dart';
import '../../../../data/orion/orion_logic.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../state/orion_state.dart';
import '../widgets/orion_motion.dart';
import '../widgets/orion_sections.dart';

/// The Orion Store catalogue, rendered like Orion's own storefront.
class OrionStoreScreen extends ConsumerStatefulWidget {
  final String? initialCategory;

  /// Opens straight on the updates list (from the Home update strip).
  final bool initialUpdates;
  const OrionStoreScreen(
      {super.key, this.initialCategory, this.initialUpdates = false});

  @override
  ConsumerState<OrionStoreScreen> createState() => _OrionStoreScreenState();
}

class _OrionStoreScreenState extends ConsumerState<OrionStoreScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  String _query = '';
  String _category = 'All';
  OrionSort _sort = OrionSort.home;
  bool _updatesOnly = false;

  /// Bumped when the visible list changes (category, sort, updates): rows get
  /// new ids, so their entrance animation plays every time, not once.
  int _epoch = 0;
  bool _showTop = false;
  List<OrionApp> _filteredApps = const [];
  String _filterKey = '';
  bool _filterBusy = false;
  int _visibleCount = 40;
  int _filterGeneration = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCategory?.trim();
    if (initial != null && initial.isNotEmpty) _category = initial;
    _updatesOnly = widget.initialUpdates;
    _scroll.addListener(() {
      final show = _scroll.hasClients && _scroll.offset > 900;
      if (show != _showTop) setState(() => _showTop = show);
      if (_scroll.hasClients && _scroll.position.extentAfter < 700 &&
          !_filterBusy && _visibleCount < _filteredApps.length) {
        setState(() => _visibleCount = (_visibleCount + 30).clamp(0, _filteredApps.length).toInt());
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _isHome =>
      _query.isEmpty && _category == 'All' && _sort == OrionSort.home && !_updatesOnly;

  Future<void> _refresh() async {
    Reveal.reset();
    ref.read(orionForceRefreshProvider.notifier).state = true;
    ref.invalidate(orionCatalogProvider);
    try {
      await ref.read(orionCatalogProvider.future);
    } catch (_) {}
  }

  void _pickCategory(String c) {
    setState(() {
      _category = c;
      _updatesOnly = false;
      _epoch++;
      _visibleCount = 40;
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orionCatalogProvider);
    final data = async.valueOrNull;
    final updates = ref.watch(orionUpdatesProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: AnimatedScale(
        scale: _showTop ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: FloatingActionButton.small(
          onPressed: () => _scroll.animateTo(0,
              duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic),
          child: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
      ),
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            _header(data),
            _searchBar(),
            if (data != null) _filters(data.apps),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: data == null
                    ? (async.hasError ? _error() : _skeleton())
                    : _body(data, updates),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _header(OrionCatalogData? d) {
    final cfg = d?.config;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(children: [
        IconButton(tooltip: 'Back', 
          onPressed: () {
            // updates opened from inside this screen go back to the storefront;
            // opened directly from Home they go back to Home
            if (_updatesOnly && !widget.initialUpdates) {
              setState(() {
                _updatesOnly = false;
                _epoch++;
              });
            } else {
              context.pop();
            }
          },
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_updatesOnly ? 'Updates' : 'Open source',
                style: TextStyle(
                    fontSize: 21, fontWeight: FontWeight.w800, color: Pal.ink)),
            if (d != null)
              Text(_updatesOnly ? 'Ready to install' : '${d.apps.length} apps',
                  style: TextStyle(fontSize: 12, color: Pal.sub)),
          ]),
        ),
        IconButton(
          tooltip: 'Refresh catalogue',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        if (cfg?.maintenanceMode == true) const SizedBox(width: 4),
      ]),
    );
  }

  Widget _searchBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration:
          BoxDecoration(color: Pal.surface, borderRadius: BorderRadius.circular(28)),
      child: TextField(
        controller: _search,
        onChanged: (v) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 220), () {
            if (mounted) setState(() => _query = v);
          });
        },
        style: TextStyle(color: Pal.ink),
        decoration: InputDecoration(
          hintText: 'Search Dark Store',
          hintStyle: TextStyle(color: Pal.mute),
          border: InputBorder.none,
          icon: Icon(Icons.search_rounded, color: Pal.sub),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(tooltip: 'Close', 
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _search.clear();
                    setState(() { _query = ''; _visibleCount = 40; });
                    final current = ref.read(orionCatalogProvider).valueOrNull;
                    if (current != null && !_isHome) _ensureFiltered(current.apps);
                  },
                ),
        ),
      ),
    );
  }

  Widget _filters(List<OrionApp> apps) {
    final cats = availableFilterCategories(apps);
    return SizedBox(
      height: 44,
      child: Row(children: [
        Expanded(
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cats.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final on = cats[i] == _category && !_updatesOnly;
              return Center(
                child: ChoiceChip(
                  label: Text(cats[i]),
                  selected: on,
                  onSelected: (_) => _pickCategory(cats[i]),
                  showCheckmark: false,
                  labelStyle: TextStyle(
                      color: on ? Colors.white : Pal.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13),
                  selectedColor: Pal.accent,
                  backgroundColor: Pal.surface,
                  side: BorderSide.none,
                ),
              );
            },
          ),
        ),
        PopupMenuButton<OrionSort>(
          tooltip: 'Sort',
          icon: const Icon(Icons.sort_rounded),
          initialValue: _sort,
          onSelected: (s) => setState(() {
            _sort = s;
            _epoch++;
            _visibleCount = 40;
          }),
          itemBuilder: (_) => [
            for (final s in OrionSort.values)
              PopupMenuItem(value: s, child: Text(s.label)),
          ],
        ),
      ]),
    );
  }

  Widget _skeleton() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8),
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: OrionSkeleton(height: 176, radius: 28),
        ),
        for (var k = 0; k < 2; k++) ...[
          const Padding(
            padding: EdgeInsets.only(left: 20, top: 28),
            child: Align(
                alignment: Alignment.centerLeft,
                child: OrionSkeleton(width: 180, height: 22, radius: 12)),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              for (var i = 0; i < 4; i++)
                const Padding(
                  padding: EdgeInsets.only(right: 20),
                  child: Column(children: [
                    OrionSkeleton(width: 76, height: 76, radius: 18),
                    SizedBox(height: 10),
                    OrionSkeleton(width: 64, height: 12, radius: 6),
                  ]),
                ),
            ]),
          ),
        ],
      ],
    );
  }

  Widget _error() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        Icon(Icons.cloud_off_rounded, size: 56, color: Pal.mute),
        const SizedBox(height: 12),
        Center(
          child: Text('Could not load the catalogue',
              style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        Center(child: TextButton(onPressed: _refresh, child: const Text('Try again'))),
      ],
    );
  }

  Widget _body(OrionCatalogData data, List<OrionApp> updates) {
    if (_updatesOnly) {
      return _results(updates, title: 'Updates available');
    }
    if (!_isHome) {
      _ensureFiltered(data.apps);
      if (_filterBusy) return const Center(child: CircularProgressIndicator());
      return _results(_filteredApps);
    }
    final cols = ref.watch(orionStorefrontProvider);
    final cfg = data.config;
    final slivers = <Widget>[];
    if (cfg?.announcement != null && cfg!.announcement!.trim().isNotEmpty) {
      slivers.add(SliverToBoxAdapter(child: _banner(brandText(cfg.announcement!.trim()))));
    }
    var i = 0;
    for (final c in cols) {
      final w = _collection(c);
      if (w != null) {
        slivers.add(SliverToBoxAdapter(
            child: Reveal(id: 'orion-$_epoch-${c.id}', index: i++, child: w)));
      }
      // Orion injects the update strip right after the hero
      if (c.type == OrionCollectionType.hero && updates.isNotEmpty) {
        slivers.add(SliverToBoxAdapter(
          child: Reveal(
            id: 'orion-updates',
            index: i++,
            child: OrionUpdateDeck(
                apps: updates,
                onTap: () {
                  if (updates.length == 1) {
                    openOrionApp(context, updates.first, 'updates');
                  } else {
                    setState(() {
                      _updatesOnly = true;
                      _epoch++;
                    });
                  }
                }),
          ),
        ));
      }
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 96)));
    return CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: slivers,
    );
  }

  Widget? _collection(OrionCollection c) {
    switch (c.type) {
      case OrionCollectionType.hero:
        return OrionHero(collection: c);
      case OrionCollectionType.bundle:
        return OrionSpotlight(collection: c);
      case OrionCollectionType.categoryCards:
        return OrionCategories(collection: c, onPick: _pickCategory);
      case OrionCollectionType.recommendationBundles:
        return OrionBundles(collection: c);
      case OrionCollectionType.ranked:
        return OrionRanked(collection: c);
      case OrionCollectionType.sortedGrid:
        return null;
      case OrionCollectionType.swimlane:
        return c.id == 'recommended_daily'
            ? OrionRecommended(collection: c)
            : OrionSwimlane(collection: c, onFilter: _pickCategory);
    }
  }

  Widget _banner(String text) => Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Pal.tint, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Icon(Icons.campaign_outlined, color: Pal.ink, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: Pal.ink, fontSize: 13)),
          ),
        ]),
      );

  void _ensureFiltered(List<OrionApp> apps) {
    final key = '${identityHashCode(apps)}|$_query|$_category|${_sort.index}';
    if (_filterKey == key) return;
    _filterKey = key;
    final generation = ++_filterGeneration;
    _filterBusy = true;
    compute(_filterOrionApps, <String, Object?>{
      'apps': apps, 'query': _query, 'category': _category, 'sort': _sort.index,
    }).then((result) {
      if (!mounted || generation != _filterGeneration) return;
      setState(() { _filteredApps = result; _filterBusy = false; _visibleCount = 40; });
    }).catchError((Object e) {
      if (!mounted || generation != _filterGeneration) return;
      setState(() => _filterBusy = false);
    });
  }

  Widget _results(List<OrionApp> list, {String? title}) {
    if (list.isEmpty) {
      // a ListView (not a bare Center) so pull-to-refresh still works on an empty result
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 360,
            child: DsEmptyState(
              icon: Icons.search_off_rounded,
              title: tr('ui_nomatch_title'),
              message: tr('ui_nomatch_hint'),
            ),
          ),
        ],
      );
    }
    return ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 96),
      itemCount: list.length.clamp(0, _visibleCount).toInt() +
          1 + (list.length > _visibleCount ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(title ?? '${list.length} apps',
                style: TextStyle(color: Pal.sub, fontSize: 13)),
          );
        }
        if (i == _visibleCount + 1 && list.length > _visibleCount) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final k = i - 1;
        return Reveal(
          id: 'orion-row-$_epoch-${list[k].id}',
          index: k,
          child: OrionAppRow(
              app: list[k],
              index: k,
              count: list.length,
              from: _updatesOnly ? 'updates' : 'list',
              action: _updatesOnly),
        );
      },
    );
  }
}


/// Search, ranking and sorting for large Orion catalogues run on a worker
/// isolate so typing and scroll frames remain responsive.
List<OrionApp> _filterOrionApps(Map<String, Object?> args) {
  final apps = (args['apps'] as List).cast<OrionApp>();
  final sort = OrionSort.values[args['sort'] as int];
  return searchApps(
    args['query'] as String,
    args['category'] as String,
    sort,
    apps,
  );
}
