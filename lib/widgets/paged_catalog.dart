import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/state/announce_provider.dart';
import '../core/state/premium_providers.dart';
import '../core/state/wishlist_providers.dart';
import '../core/utils/app_size.dart';
import '../core/utils/image_cache.dart';
import '../core/utils/providers.dart';
import '../data/models/app_box_config.dart';
import '../data/models/app_model.dart';
import '../features/fdroid/presentation/widgets/fdroid_feed.dart'
    show FdroidSkeletonRow;
import '../features/orion/presentation/widgets/orion_motion.dart' show Reveal;
import '../theme/palette.dart';
import 'store_scaffold.dart' show AppTileCard;
import '../core/utils/dispose_later.dart';
import 'tappable.dart';

enum CatalogSource { all, darkstore, orion, fdroid, saved }

enum CatalogSort { az, za, rating }

enum CatalogLayout { list, grid }

/// Everything the member chose in one catalogue (kept in a provider so the
/// choice survives switching tabs / Discover <-> All apps).
class CatalogView {
  final CatalogSource source;
  final CatalogSort sort;
  final CatalogLayout layout;
  final bool adFree;
  final bool small;
  final int page;
  const CatalogView({
    this.source = CatalogSource.all,
    this.sort = CatalogSort.az,
    this.layout = CatalogLayout.list,
    this.adFree = false,
    this.small = false,
    this.page = 0,
  });

  CatalogView copyWith({
    CatalogSource? source,
    CatalogSort? sort,
    CatalogLayout? layout,
    bool? adFree,
    bool? small,
    int? page,
  }) =>
      CatalogView(
        source: source ?? this.source,
        sort: sort ?? this.sort,
        layout: layout ?? this.layout,
        adFree: adFree ?? this.adFree,
        small: small ?? this.small,
        page: page ?? this.page,
      );
}

final catalogViewProvider =
    StateProvider.family<CatalogView, String>((ref, scope) => const CatalogView());

/// Pure page maths (unit-tested).
class CatalogPaging {
  CatalogPaging._();

  static int pageCount(int total, int size) =>
      total <= 0 ? 1 : (total + size - 1) ~/ size;

  /// Page buttons to draw for [page] of [pages] (0-based); `null` = "…".
  static List<int?> window(int page, int pages) {
    if (pages <= 7) return [for (var i = 0; i < pages; i++) i];
    final s = <int>{0, pages - 1, page, page - 1, page + 1}
      ..removeWhere((e) => e < 0 || e >= pages);
    final l = s.toList()..sort();
    final out = <int?>[];
    for (var i = 0; i < l.length; i++) {
      if (i > 0 && l[i] - l[i - 1] > 1) out.add(null);
      out.add(l[i]);
    }
    return out;
  }

  static String letterOf(String name) {
    final t = name.trim();
    if (t.isEmpty) return '#';
    final c = t[0].toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(c) ? c : '#';
  }
}

/// The catalogue: ONE page of apps at a time (never an endless list), with
/// source tabs (DarkStore · Orion · F-Droid · Saved), sorting, a page bar with
/// "go to page", an A–Z jump strip and — for Premium — Ad-free / Small-size
/// filters and a grid layout. Order of "All": DarkStore, then Orion, then
/// F-Droid.
class CatalogPager extends ConsumerStatefulWidget {
  /// Separate state per place (`home`, `games`).
  final String scope;
  final List<AppModel> darkstore;
  final List<AppModel> orion;
  final List<AppModel> fdroid;
  final bool showSources;
  final bool loading;

  /// Keep the incoming order (the caller already sorted) and hide the sort chips.
  final bool keepOrder;
  final Widget Function(BuildContext context, AppModel app) rowBuilder;

  const CatalogPager({
    super.key,
    required this.scope,
    required this.rowBuilder,
    this.darkstore = const [],
    this.orion = const [],
    this.fdroid = const [],
    this.showSources = true,
    this.loading = false,
    this.keepOrder = false,
  });

  @override
  ConsumerState<CatalogPager> createState() => _CatalogPagerState();
}

class _CatalogPagerState extends ConsumerState<CatalogPager> {
  final GlobalKey _topKey = GlobalKey();

  // memo of the merged / filtered / sorted list
  List<AppModel> _memo = const [];
  Map<String, int> _firsts = const {};
  String _memoSig = '';
  Object? _a, _b, _c;

  static int _byName(AppModel a, AppModel b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  static bool _isSmall(AppModel a) {
    final mb = AppSize.parse(a.size)?.mb;
    return mb != null && mb <= 25;
  }

  void _set(CatalogView Function(CatalogView) f) {
    final n = ref.read(catalogViewProvider(widget.scope).notifier);
    n.state = f(n.state);
  }

  void _gate() {
    final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: const Text('Premium feature. Premium is earned by inviting friends.'),
      action: SnackBarAction(
          label: 'Open', onPressed: () => context.push('/referral')),
    ));
  }

  void _goPage(int p) {
    _set((v) => v.copyWith(page: p));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _topKey.currentContext;
      if (c != null && c.mounted) {
        Scrollable.ensureVisible(c,
            alignment: 0.02,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic);
      }
    });
  }

  List<AppModel> _list(CatalogView v, bool premium, List<String> saved,
      Map<String, AppModel> index) {
    final adFree = v.adFree && premium;
    final small = v.small && premium;
    final sig = '${v.source}|${v.sort}|$adFree|$small|${widget.keepOrder}|'
        '${v.source == CatalogSource.saved ? saved.join(',') : ''}|'
        '${index.length}';
    if (sig == _memoSig &&
        identical(widget.darkstore, _a) &&
        identical(widget.orion, _b) &&
        identical(widget.fdroid, _c)) {
      return _memo;
    }
    List<AppModel> prep(Iterable<AppModel> src) {
      final l = src
          .where((a) => (!adFree || !a.hasAds) && (!small || _isSmall(a)))
          .toList();
      if (!widget.keepOrder) switch (v.sort) {
        case CatalogSort.az:
          l.sort(_byName);
        case CatalogSort.za:
          l.sort((a, b) => _byName(b, a));
        case CatalogSort.rating:
          l.sort((a, b) {
            final c = b.rating.compareTo(a.rating);
            return c != 0 ? c : _byName(a, b);
          });
      }
      return l;
    }

    final out = switch (v.source) {
      CatalogSource.all => [
          ...prep(widget.darkstore),
          ...prep(widget.orion),
          ...prep(widget.fdroid),
        ],
      CatalogSource.darkstore => prep(widget.darkstore),
      CatalogSource.orion => prep(widget.orion),
      CatalogSource.fdroid => prep(widget.fdroid),
      CatalogSource.saved =>
        prep([for (final id in saved) if (index[id] != null) index[id]!]),
    };
    final firsts = <String, int>{};
    if (v.sort == CatalogSort.az && !widget.keepOrder) {
      for (var i = 0; i < out.length; i++) {
        firsts.putIfAbsent(CatalogPaging.letterOf(out[i].name), () => i);
      }
    }
    _memo = out;
    _firsts = firsts;
    _memoSig = sig;
    _a = widget.darkstore;
    _b = widget.orion;
    _c = widget.fdroid;
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(catalogViewProvider(widget.scope));
    final premium = ref.watch(isPremiumProvider);
    final saved = ref.watch(wishlistProvider);
    final index = v.source == CatalogSource.saved
        ? ref.watch(appIndexProvider)
        : const <String, AppModel>{};
    final list = _list(v, premium, saved, index);
    final grid = premium && v.layout == CatalogLayout.grid;
    final size = grid ? 24 : 20;
    final pages = CatalogPaging.pageCount(list.length, size);
    final page = v.page.clamp(0, pages - 1).toInt();
    final from = page * size;
    final to = math.min(list.length, from + size);
    final slice = list.sublist(from, to);

    // next page icons are fetched while this one is read: flipping is instant
    if (to < list.length) {
      ImageHub.warm(
          list.sublist(to, math.min(list.length, to + size)).map((a) => a.logo),
          px: 160,
          max: 24);
    }

    final sig = '${v.source.name}|${v.sort.name}|$grid|${v.adFree}|${v.small}|$page';

    return Column(
      key: _topKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showSources) _sourceChips(v, saved.length),
        _toolbar(v, premium, grid),
        if (!widget.keepOrder &&
            v.source != CatalogSource.all &&
            v.sort == CatalogSort.az &&
            _firsts.length > 1)
          _letters(page, size, list),
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (cur, prev) => Stack(
              alignment: Alignment.topCenter,
              children: [...prev, if (cur != null) cur],
            ),
            transitionBuilder: (child, anim) =>
                FadeTransition(opacity: anim, child: child),
            child: KeyedSubtree(
              key: ValueKey(sig),
              child: _body(slice, sig, grid, list.isEmpty),
            ),
          ),
        ),
        if (list.isNotEmpty) _pageBar(page, pages, from, to, list.length),
        const SizedBox(height: 110),
      ],
    );
  }

  Widget _body(List<AppModel> slice, String sig, bool grid, bool empty) {
    if (empty) {
      if (widget.loading) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Column(children: [
            for (var i = 0; i < 6; i++)
              const Padding(
                  padding: EdgeInsets.only(bottom: 10), child: FdroidSkeletonRow()),
          ]),
        );
      }
      return Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.search_off_rounded, size: 40, color: Pal.mute),
            const SizedBox(height: 8),
            Text('No apps match these filters',
                style: TextStyle(color: Pal.sub, fontWeight: FontWeight.w600)),
            TextButton(
              onPressed: () => _set((v) => v.copyWith(
                  adFree: false, small: false, source: CatalogSource.all, page: 0)),
              child: const Text('Reset filters'),
            ),
          ]),
        ),
      );
    }
    if (grid) {
      final box = ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          // Default card: the original 3-column ratio grid. A customised card (admin "App box")
          // sizes its rows from the card itself instead.
          gridDelegate: box.needsExtent
              ? SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: box.gridColumns,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: box.tileHeight(MediaQuery.textScalerOf(context).scale(1)),
                )
              : const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: .68,
                ),
          itemCount: slice.length,
          itemBuilder: (context, i) {
            final a = slice[i];
            final tag = 'catalog-${widget.scope}-${a.id}';
            return Reveal(
              id: '$sig|${a.id}',
              index: i,
              child: AppTileCard(
                name: a.name,
                logo: a.logo,
                subtitle: a.sizeLabel.isNotEmpty ? a.sizeLabel : a.category,
                rating: a.rating > 0 ? a.rating : null,
                tag: AppBoxConfig.tagFor(a),
                heroTag: tag,
                onTap: () => context.push('/app/${a.id}', extra: tag),
              ),
            );
          },
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(children: [
        for (var i = 0; i < slice.length; i++)
          Padding(
            key: ValueKey(slice[i].id),
            padding: const EdgeInsets.only(bottom: 10),
            child: Reveal(
              id: '$sig|${slice[i].id}',
              index: i,
              child: widget.rowBuilder(context, slice[i]),
            ),
          ),
      ]),
    );
  }

  // ───────────────────────── controls ─────────────────────────

  Widget _chip(String label,
      {required bool selected,
      required VoidCallback onTap,
      int? count,
      bool locked = false,
      IconData? icon}) {
    final fg = selected ? Colors.white : Pal.ink;
    return Padding(padding: const EdgeInsets.only(right: 8), child: Tappable(
radius: BorderRadius.circular(20), selected: selected,

      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Pal.accent : Pal.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Pal.accent : Pal.line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
          ],
          Text(label,
              style: TextStyle(
                  color: fg, fontSize: 12.5, fontWeight: FontWeight.w700)),
          if (count != null) ...[
            const SizedBox(width: 5),
            Text(_fmt(count),
                style: TextStyle(
                    color: selected ? Colors.white70 : Pal.sub,
                    fontSize: 11,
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

  static String _fmt(int n) => n >= 1000
      ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k'
      : '$n';

  Widget _sourceChips(CatalogView v, int savedCount) {
    void pick(CatalogSource s) =>
        _set((x) => x.copyWith(source: s, page: 0));
    final d = widget.darkstore.length,
        o = widget.orion.length,
        f = widget.fdroid.length;
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        children: [
          _chip('All',
              selected: v.source == CatalogSource.all,
              count: d + o + f,
              onTap: () => pick(CatalogSource.all)),
          if (d > 0)
            _chip('DarkStore',
                selected: v.source == CatalogSource.darkstore,
                count: d,
                onTap: () => pick(CatalogSource.darkstore)),
          if (o > 0)
            _chip('Orion',
                selected: v.source == CatalogSource.orion,
                count: o,
                onTap: () => pick(CatalogSource.orion)),
          if (f > 0)
            _chip('F-Droid',
                selected: v.source == CatalogSource.fdroid,
                count: f,
                onTap: () => pick(CatalogSource.fdroid)),
          _chip('Saved',
              icon: Icons.favorite_rounded,
              selected: v.source == CatalogSource.saved,
              count: savedCount,
              onTap: () => pick(CatalogSource.saved)),
        ],
      ),
    );
  }

  Widget _toolbar(CatalogView v, bool premium, bool grid) {
    void sort(CatalogSort s) => _set((x) => x.copyWith(sort: s, page: 0));
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        children: [
          if (!widget.keepOrder) ...[
            _chip('A–Z',
                selected: v.sort == CatalogSort.az,
                onTap: () => sort(CatalogSort.az)),
            _chip('Z–A',
                selected: v.sort == CatalogSort.za,
                onTap: () => sort(CatalogSort.za)),
            _chip('Top rated',
                icon: Icons.star_rounded,
                selected: v.sort == CatalogSort.rating,
                onTap: () => sort(CatalogSort.rating)),
          ],
          _chip('Ad-free',
              selected: v.adFree && premium,
              locked: !premium,
              onTap: () => premium
                  ? _set((x) => x.copyWith(adFree: !x.adFree, page: 0))
                  : _gate()),
          _chip('Under 25 MB',
              selected: v.small && premium,
              locked: !premium,
              onTap: () => premium
                  ? _set((x) => x.copyWith(small: !x.small, page: 0))
                  : _gate()),
          _chip(grid ? 'Grid' : 'List',
              icon: grid ? Icons.grid_view_rounded : Icons.view_agenda_outlined,
              selected: grid,
              locked: !premium,
              onTap: () => premium
                  ? _set((x) => x.copyWith(
                      layout: grid ? CatalogLayout.list : CatalogLayout.grid,
                      page: 0))
                  : _gate()),
        ],
      ),
    );
  }

  Widget _letters(int page, int size, List<AppModel> list) {
    final cur = list.isEmpty
        ? ''
        : CatalogPaging.letterOf(list[math.min(page * size, list.length - 1)].name);
    final keys = _firsts.keys.toList()
      ..sort((a, b) => a == '#' ? -1 : (b == '#' ? 1 : a.compareTo(b)));
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
        children: [
          for (final k in keys)
            Padding(padding: const EdgeInsets.only(right: 4), child: Tappable(
radius: BorderRadius.circular(10), label: 'Jump to $k',

              onTap: () => _goPage((_firsts[k]! ~/ size)),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: k == cur ? Pal.accent.withOpacity(.16) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(k,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: k == cur ? Pal.accent : Pal.sub)),
              ),
            )),
        ],
      ),
    );
  }

  Widget _pageBar(int page, int pages, int from, int to, int total) {
    Widget arrow(IconData i, bool on, VoidCallback t, String label) => Semantics(
          button: true,
          enabled: on,
          label: label,
          excludeSemantics: true,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Material(
                color: Pal.surface,
                shape: CircleBorder(side: BorderSide(color: Pal.line)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: on ? t : null,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(i,
                        size: 22,
                        color: on ? Pal.ink : Pal.mute.withOpacity(.4)),
                  ),
                ),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 0),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          arrow(Icons.chevron_left_rounded, page > 0, () => _goPage(page - 1),
              'Previous page'),
          const SizedBox(width: 6),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in CatalogPaging.window(page, pages))
                  p == null
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text('…', style: TextStyle(color: Pal.mute)))
                      : Semantics(
                          button: true,
                          selected: p == page,
                          label: 'Page ${p + 1}',
                          excludeSemantics: true,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => _goPage(p),
                            child: SizedBox(
                              height: 48,
                              child: Center(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  constraints:
                                      const BoxConstraints(minWidth: 36),
                                  height: 36,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p == page
                                        ? Pal.accent
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Text('${p + 1}',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: p == page
                                              ? Colors.white
                                              : Pal.ink)),
                                ),
                              ),
                            ),
                          ),
                        ),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          arrow(Icons.chevron_right_rounded, page < pages - 1,
              () => _goPage(page + 1), 'Next page'),
        ]),
        const SizedBox(height: 8),
        Tappable(
minSize: 48, radius: BorderRadius.circular(8),

          onTap: pages > 1 ? () => _askPage(pages, page) : null,
          child: Text(
            '${from + 1}–$to of $total${pages > 1 ? '  ·  tap to go to a page' : ''}',
            style: TextStyle(
                color: Pal.sub, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }

  Future<void> _askPage(int pages, int page) async {
    final c = TextEditingController();
    final go = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: '1 – $pages'),
          onSubmitted: (s) => Navigator.pop(ctx, int.tryParse(s)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(c.text)),
              child: const Text('Go')),
        ],
      ),
    );
    disposeLater(c);
    if (go != null && mounted) _goPage((go - 1).clamp(0, pages - 1).toInt());
  }
}
