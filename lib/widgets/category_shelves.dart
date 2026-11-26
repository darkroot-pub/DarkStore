import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/catalog/catalog_worker.dart' show CatalogHub;
import '../core/state/perf_settings.dart';
import '../core/state/premium_providers.dart';
import '../core/utils/app_size.dart';
import '../core/utils/game_categories.dart';
import '../data/models/app_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart'
    show Reveal, SpringTap;
import '../features/orion/presentation/widgets/orion_sections.dart'
    show OrionSectionTitle;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'wishlist_button.dart';
import 'tappable.dart';

/// One shelf: a short horizontal preview plus the full list for "See all".
/// [full] is ordered DarkStore -> Orion -> F-Droid.
class ShelfData {
  final String id;
  final String title;
  final List<AppModel> preview;
  final List<AppModel> full;
  final String? subtitle;

  /// Set when the full list lives in the catalogue worker isolate and is read page
  /// by page ([CatalogHub.page]); then [full] is empty and [fullCount] is the size.
  final String? listKey;
  final int fullCount;
  const ShelfData(this.id, this.title, this.preview, this.full,
      {this.subtitle, this.listKey, this.fullCount = -1});

  int get count => fullCount >= 0 ? fullCount : full.length;
}

const int _kPreview = 12;

int _score(AppModel a) => (a.isFeatured ? 4 : 0) + (a.isPopular ? 2 : 0);

int _byName(AppModel a, AppModel b) =>
    a.name.toLowerCase().compareTo(b.name.toLowerCase());

List<AppModel> _rankDark(List<AppModel> l) {
  final o = List<AppModel>.of(l);
  o.sort((a, b) {
    final c = _score(b) - _score(a);
    if (c != 0) return c;
    final r = b.rating.compareTo(a.rating);
    return r != 0 ? r : _byName(a, b);
  });
  return o;
}

List<AppModel> _rankFd(List<AppModel> l) =>
    [...l.where((a) => a.isRecent), ...l.where((a) => !a.isRecent)];

/// Preview of up to 12 apps that keeps the source order (DarkStore, Orion,
/// F-Droid) but always leaves a few places for F-Droid when it has apps.
List<AppModel> _mixPreview(
    List<AppModel> ds, List<AppModel> orion, List<AppModel> fd) {
  final d = ds.take(_kPreview).toList();
  final left = _kPreview - d.length;
  final fdReserve = math.min(3, fd.length);
  final o = orion.take(math.max(0, left - fdReserve)).toList();
  final f = fd.take(math.max(0, left - o.length)).toList();
  return [...d, ...o, ...f];
}

class _G {
  final String label;
  final List<List<AppModel>> src = [<AppModel>[], <AppModel>[], <AppModel>[]];
  _G(this.label);
  int get count => src[0].length + src[1].length + src[2].length;
}

/// "Top in <category>" shelves across all three sources, biggest categories
/// first. With [mergeGames] every game genre counts as one "Games" category.
List<ShelfData> buildCategoryShelves({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
  bool mergeGames = true,
  int minApps = 4,
  int maxShelves = 14,
}) {
  final groups = <String, _G>{};
  final lists = [ds, orion, fd];
  for (var s = 0; s < 3; s++) {
    for (final a in lists[s]) {
      final raw = a.category.trim();
      final game = mergeGames && isGameCategory(raw);
      final key = game ? 'games' : raw.toLowerCase();
      if (key.isEmpty || key == 'other' || key == 'unknown') continue;
      groups.putIfAbsent(key, () => _G(game ? 'Games' : raw)).src[s].add(a);
    }
  }
  final sorted = groups.entries.where((e) => e.value.count >= minApps).toList()
    ..sort((a, b) {
      final c = b.value.count.compareTo(a.value.count);
      return c != 0 ? c : a.value.label.compareTo(b.value.label);
    });
  final out = <ShelfData>[];
  for (final e in sorted.take(maxShelves)) {
    final d = _rankDark(e.value.src[0]);
    final o = e.value.src[1];
    final f = _rankFd(e.value.src[2]);
    out.add(ShelfData('cat-${e.key}', 'Top in ${e.value.label}',
        _mixPreview(d, o, f), [...d, ...o, ...f]));
  }
  return out;
}

/// Same as [buildCategoryShelves] but gives the UI thread back every few hundred
/// apps, so building shelves for ~7,000 apps never freezes a frame.
Future<List<ShelfData>> buildCategoryShelvesAsync({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
  bool mergeGames = true,
  int minApps = 4,
  int maxShelves = 14,
}) async {
  final groups = <String, _G>{};
  final lists = [ds, orion, fd];
  var n = 0;
  for (var s = 0; s < 3; s++) {
    for (final a in lists[s]) {
      if (++n % 500 == 0) await Future<void>.delayed(Duration.zero);
      final raw = a.category.trim();
      final game = mergeGames && isGameCategory(raw);
      final key = game ? 'games' : raw.toLowerCase();
      if (key.isEmpty || key == 'other' || key == 'unknown') continue;
      groups.putIfAbsent(key, () => _G(game ? 'Games' : raw)).src[s].add(a);
    }
  }
  final sorted = groups.entries.where((e) => e.value.count >= minApps).toList()
    ..sort((a, b) {
      final c = b.value.count.compareTo(a.value.count);
      return c != 0 ? c : a.value.label.compareTo(b.value.label);
    });
  final out = <ShelfData>[];
  for (final e in sorted.take(maxShelves)) {
    await Future<void>.delayed(Duration.zero);
    final d = _rankDark(e.value.src[0]);
    final o = e.value.src[1];
    final f = _rankFd(e.value.src[2]);
    out.add(ShelfData('cat-${e.key}', 'Top in ${e.value.label}',
        _mixPreview(d, o, f), [...d, ...o, ...f]));
  }
  return out;
}

/// Chunked version of [buildThemedShelves] (size parsing is the slow part).
Future<List<ShelfData>> buildThemedShelvesAsync({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
}) async {
  final out = <ShelfData>[];
  final rated = ds.where((a) => a.rating > 0).toList()
    ..sort((a, b) => b.rating.compareTo(a.rating));
  if (rated.length >= 3) {
    out.add(ShelfData('rated', 'Highest rated on DarkStore',
        rated.take(_kPreview).toList(), rated));
  }
  final sized = <(AppModel, double)>[];
  var n = 0;
  for (final list in [ds, orion, fd]) {
    for (final a in list) {
      if (++n % 300 == 0) await Future<void>.delayed(Duration.zero);
      final mb = AppSize.parse(a.size)?.mb;
      if (mb != null && mb > 0 && mb <= 10) sized.add((a, mb));
    }
  }
  sized.sort((x, y) => x.$2.compareTo(y.$2));
  final tiny = [for (final e in sized) e.$1];
  if (tiny.length >= 4) {
    out.add(ShelfData('tiny', 'Tiny apps · under 10 MB',
        tiny.take(_kPreview).toList(), tiny));
  }
  final fresh = fd.where((a) => a.isRecent).toList();
  if (fresh.length >= 4) {
    out.add(ShelfData('fresh', 'Recently updated on F-Droid',
        fresh.take(_kPreview).toList(), fresh));
  }
  return out;
}

/// One shelf per source for a single chosen category.
List<ShelfData> buildSourceShelves(
  String category, {
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
}) {
  final out = <ShelfData>[];
  void add(String id, String suffix, List<AppModel> l) {
    if (l.isEmpty) return;
    out.add(ShelfData('src-$id', 'Top in $category$suffix',
        l.take(_kPreview).toList(), l));
  }

  add('ds', ' · DarkStore', _rankDark(ds));
  add('orion', ' · Orion', orion);
  add('fd', ' · F-Droid', _rankFd(fd));
  return out;
}

/// Themed shelves that break up the category shelves.
List<ShelfData> buildThemedShelves({
  required List<AppModel> ds,
  required List<AppModel> orion,
  required List<AppModel> fd,
}) {
  final out = <ShelfData>[];
  final rated = ds.where((a) => a.rating > 0).toList()
    ..sort((a, b) => b.rating.compareTo(a.rating));
  if (rated.length >= 3) {
    out.add(ShelfData('rated', 'Highest rated on DarkStore',
        rated.take(_kPreview).toList(), rated));
  }
  final all = [...ds, ...orion, ...fd];
  // parse each size once (parsing inside a sort comparator was slow)
  final sized = <(AppModel, double)>[];
  for (final a in all) {
    final mb = AppSize.parse(a.size)?.mb;
    if (mb != null && mb > 0 && mb <= 10) sized.add((a, mb));
  }
  sized.sort((x, y) => x.$2.compareTo(y.$2));
  final tiny = [for (final e in sized) e.$1];
  if (tiny.length >= 4) {
    out.add(ShelfData('tiny', 'Tiny apps · under 10 MB',
        tiny.take(_kPreview).toList(), tiny));
  }
  final fresh = fd.where((a) => a.isRecent).toList();
  if (fresh.length >= 4) {
    out.add(ShelfData('fresh', 'Recently updated on F-Droid',
        fresh.take(_kPreview).toList(), fresh));
  }
  return out;
}

/// Themed shelves are dropped in after the 2nd, 5th and 8th category shelf.
List<ShelfData> mixShelves(List<ShelfData> cats, List<ShelfData> themed) {
  final out = <ShelfData>[];
  var t = 0;
  for (var i = 0; i < cats.length; i++) {
    out.add(cats[i]);
    if ((i == 1 || i == 4 || i == 7) && t < themed.length) out.add(themed[t++]);
  }
  while (t < themed.length) {
    out.add(themed[t++]);
  }
  return out;
}

// ───────────────────────── shelf widget ─────────────────────────

/// "Top in X" lane: big title, round arrow, icons that scroll sideways.
class CategoryShelf extends StatefulWidget {
  final ShelfData data;
  final String revealId;
  final int index;
  const CategoryShelf(
      {super.key,
      required this.data,
      required this.revealId,
      this.index = 0});

  @override
  State<CategoryShelf> createState() => _CategoryShelfState();
}

class _CategoryShelfState extends State<CategoryShelf> {
  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final revealId = widget.revealId;
    final index = widget.index;
    final more = data.count > data.preview.length;
    final body = Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          OrionSectionTitle(data.title,
              subtitle: '${data.count} apps',
              onMore: () => showShelfSheet(context, data)),
          SizedBox(
            height: 160,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              cacheExtent: PerfSettings.listExtent(500),
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: data.preview.length + (more ? 1 : 0),
              itemBuilder: (ctx, i) {
                if (i == data.preview.length) {
                  return _SeeAllTile(
                      count: data.count - data.preview.length,
                      onTap: () => showShelfSheet(ctx, data));
                }
                return RepaintBoundary(child: _ShelfTile(app: data.preview[i]));
              },
            ),
          ),
        ]),
      );
    return index < 2
        ? Reveal(id: revealId, index: index, child: body)
        : body;
  }
}

class _ShelfTile extends StatelessWidget {
  final AppModel app;
  const _ShelfTile({required this.app});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      child: SpringTap(
        onTap: () => context.push('/app/${app.id}'),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(.14),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: AppIcon(url: app.logo, size: 84, radius: 20, name: app.name),
                ),
                // rating chip hangs off the icon's lower edge (inside the old 8px gap)
                if (app.rating > 0)
                  Positioned(
                    right: 4,
                    bottom: -6,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Pal.surface,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: Pal.line, width: .8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(.10),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.star_rounded, size: 11, color: Pal.star),
                            const SizedBox(width: 1),
                            Text(app.rating.toStringAsFixed(1),
                                style: TextStyle(
                                    fontSize: 11,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                    color: Pal.ink)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              width: double.infinity,
              child: Text(app.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Pal.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
            SizedBox(
              width: double.infinity,
              child: Text(app.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Pal.sub, fontSize: 11.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SeeAllTile extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _SeeAllTile({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      child: SpringTap(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: Pal.accent.withOpacity(.14),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(Icons.arrow_forward_rounded, color: Pal.accent, size: 30),
            ),
            const SizedBox(height: 8),
            Text('+$count more',
                style: TextStyle(
                    color: Pal.accentText, fontSize: 13, fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── "see all" sheet ─────────────────────────

Future<void> showShelfSheet(BuildContext context, ShelfData data) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Pal.surface,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => _ShelfSheet(data: data),
  );
}

enum _Sort { top, az, rating }

class _ShelfSheet extends ConsumerStatefulWidget {
  final ShelfData data;
  const _ShelfSheet({required this.data});
  @override
  ConsumerState<_ShelfSheet> createState() => _ShelfSheetState();
}

class _ShelfSheetState extends ConsumerState<_ShelfSheet> {
  static const int _step = 25;
  int _src = -1; // -1 all, 0 DarkStore, 1 Orion, 2 F-Droid
  _Sort _sort = _Sort.top;
  bool _adFree = false, _small = false;
  int _shown = _step;

  // Remote mode: the full list lives in the catalogue worker and is read page by page.
  List<AppModel> _items = const [];
  int _total = 0;
  List<int> _remoteCounts = const [0, 0, 0];
  bool _fetching = false;
  int _gen = 0;
  bool get _remote => widget.data.listKey != null;

  static int _srcOf(AppModel a) => a.isFdroid ? 2 : (a.isOrion ? 1 : 0);

  @override
  void initState() {
    super.initState();
    if (_remote) _fetch(reset: true);
  }

  Future<void> _fetch({required bool reset}) async {
    final gen = ++_gen;
    setState(() => _fetching = true);
    try {
      final premium = ref.read(isPremiumProvider);
      final p = await CatalogHub.page(
        widget.data.listKey!,
        source: _src,
        sort: _sort.index,
        adFree: _adFree && premium,
        small: _small && premium,
        offset: reset ? 0 : _items.length,
        limit: _step,
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        _items = reset ? p.items : [..._items, ...p.items];
        _total = p.total;
        _remoteCounts = p.sourceCounts;
        _fetching = false;
      });
    } catch (_) {
      if (mounted && gen == _gen) setState(() => _fetching = false);
    }
  }

  void _reset(VoidCallback f) {
    setState(() {
      f();
      _shown = _step;
    });
    if (_remote) _fetch(reset: true);
  }

  void _gate() {
    final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    m.showSnackBar(const SnackBar(
        content: Text('Premium feature. Premium is earned by inviting friends.')));
  }

  Widget _chip(String label,
      {required bool on,
      required VoidCallback onTap,
      int? count,
      bool locked = false}) {
    final fg = on ? Colors.white : Pal.ink;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tappable(
      radius: BorderRadius.circular(20), selected: on,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Pal.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? Pal.accent : Pal.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label,
              style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w700)),
          if (count != null) ...[
            const SizedBox(width: 5),
            Text('$count',
                style: TextStyle(
                    color: on ? Colors.white70 : Pal.sub,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ],
          if (locked) ...[
            const SizedBox(width: 5),
            Icon(Icons.lock_rounded, size: 12, color: Pal.gold),
          ],
        ]),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(isPremiumProvider);
    final remote = _remote;
    final all = remote ? const <AppModel>[] : widget.data.full;
    var counts = [0, 0, 0];
    if (remote) {
      counts = _remoteCounts;
    } else {
      for (final a in all) {
        counts[_srcOf(a)]++;
      }
    }
    final multi = counts.where((c) => c > 0).length > 1;
    final adFree = _adFree && premium, small = _small && premium;
    var list = remote
        ? _items
        : all.where((a) {
            if (_src >= 0 && _srcOf(a) != _src) return false;
            if (adFree && a.hasAds) return false;
            if (small) {
              final mb = AppSize.parse(a.size)?.mb;
              if (mb == null || mb > 25) return false;
            }
            return true;
          }).toList();
    if (!remote) {
      switch (_sort) {
        case _Sort.top:
          break;
        case _Sort.az:
          list.sort(_byName);
        case _Sort.rating:
          list.sort((a, b) {
            final c = b.rating.compareTo(a.rating);
            return c != 0 ? c : _byName(a, b);
          });
      }
    }
    final totalCount = remote ? _total : list.length;
    final shown = remote ? list.length : math.min(_shown, list.length);
    final allCount = remote ? counts.fold<int>(0, (x, y) => x + y) : all.length;
    const names = ['DarkStore', 'Orion', 'F-Droid'];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .68,
      minChildSize: .4,
      maxChildSize: .94,
      builder: (_, sc) {
        // Build rows lazily: an eager ListView(children:) mounted every row
        // (and its image request) as soon as the sheet opened, and grew without
        // bound as the user tapped "Show more".
        final hasEmpty = list.isEmpty;
        final hasFooter = shown < totalCount;
        final count = 3 + (hasEmpty ? 1 : shown) + (hasFooter ? 1 : 0);
        return ListView.builder(
          controller: sc,
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: count,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                      color: Pal.line, borderRadius: BorderRadius.circular(4)),
                ),
              );
            }
            if (index == 1) {
              return OrionSectionTitle(widget.data.title,
                  subtitle:
                      widget.data.subtitle ?? '${widget.data.count} apps');
            }
            if (index == 2) {
              return SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 4),
                  children: [
                    if (multi) ...[
                      _chip('All',
                          on: _src < 0,
                          count: allCount,
                          onTap: () => _reset(() => _src = -1)),
                      for (var s = 0; s < 3; s++)
                        if (counts[s] > 0)
                          _chip(names[s],
                              on: _src == s,
                              count: counts[s],
                              onTap: () => _reset(() => _src = s)),
                    ],
                    _chip('Top',
                        on: _sort == _Sort.top,
                        onTap: () => _reset(() => _sort = _Sort.top)),
                    _chip('A–Z',
                        on: _sort == _Sort.az,
                        onTap: () => _reset(() => _sort = _Sort.az)),
                    _chip('Rating',
                        on: _sort == _Sort.rating,
                        onTap: () => _reset(() => _sort = _Sort.rating)),
                    _chip('Ad-free',
                        on: adFree,
                        locked: !premium,
                        onTap: () =>
                            premium ? _reset(() => _adFree = !_adFree) : _gate()),
                    _chip('Under 25 MB',
                        on: small,
                        locked: !premium,
                        onTap: () =>
                            premium ? _reset(() => _small = !_small) : _gate()),
                  ],
                ),
              );
            }
            if (index == 3 && hasEmpty) {
              if (remote && _fetching) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child:
                      Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
                );
              }
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Center(
                    child: Text('No apps match these filters',
                        style: TextStyle(color: Pal.sub))),
              );
            }
            final row = index - 3 - (hasEmpty ? 1 : 0);
            if (row < shown) {
              final a = list[row];
              return _SheetRow(
                key: ValueKey(a.id),
                app: a,
                onTap: () {
                  final router = GoRouter.of(context);
                  Navigator.of(context).pop();
                  router.push('/app/${a.id}');
                },
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                onPressed: remote
                    ? (_fetching ? null : () => _fetch(reset: false))
                    : () => setState(() => _shown += _step),
                child: _fetching && remote
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(
                        'Show ${math.min(_step, totalCount - shown)} more · ${totalCount - shown} left'),
              ),
            );
          },
        );
      },
    );
  }
}

class _SheetRow extends StatelessWidget {
  final AppModel app;
  final VoidCallback onTap;
  const _SheetRow({super.key, required this.app, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final src = app.isFdroid ? 'F-Droid' : (app.isOrion ? 'Orion' : 'DarkStore');
    final sub = [
      if (app.developer.isNotEmpty) app.developer,
      if (app.sizeLabel.isNotEmpty) app.sizeLabel,
    ].join(' · ');
    return SpringTap(
      onTap: onTap,
      radius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
        child: Row(children: [
          AppIcon(url: app.logo, size: 56, radius: 14, name: app.name),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.layers_outlined, size: 13, color: Pal.accent),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(app.category.isEmpty ? src : app.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.sub, fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Text(src.toUpperCase(),
                    style: TextStyle(
                        color: app.isFdroid || app.isOrion ? Pal.mute : Pal.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .4)),
              ]),
              const SizedBox(height: 2),
              Text(app.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w700)),
              if (sub.isNotEmpty)
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Pal.sub, fontSize: 13)),
            ]),
          ),
          if (app.rating > 0) ...[
            const Icon(Icons.star_rounded, size: 16, color: Color(0xFFE08A00)),
            const SizedBox(width: 2),
            Text(app.rating.toStringAsFixed(1),
                style: TextStyle(color: Pal.sub, fontSize: 13)),
            const SizedBox(width: 4),
          ],
          WishlistButton(app.id),
        ]),
      ),
    );
  }
}
