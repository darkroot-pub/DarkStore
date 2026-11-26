import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/catalog/catalog_worker.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/recommend/recommender.dart' show Suggestion;
import '../../../../core/search/search_engine.dart';
import '../../../../core/search/search_log.dart';
import '../../../../core/services/search_history.dart';
import '../../../../core/services/voice_search_service.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/state/installed_snapshot.dart';
import '../../../../core/state/recommend_provider.dart';
import '../../../../core/state/search_provider.dart';
import '../../../../core/utils/providers.dart';
import '../../../../core/utils/safe_back.dart';
import '../../../../data/models/app_box_config.dart';
import '../../../../data/models/app_model.dart';
import '../../../../data/models/search_config.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/developer_name_text.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/suggestion_shelf.dart';
import '../../../../widgets/ui_kit.dart';
import '../../../fdroid/presentation/widgets/fdroid_feed.dart';
import '../../../../core/state/source_settings.dart';

/// Which catalogue the user is filtering to.
enum _SourceFilter { all, store, orion, fdroid }

class SearchScreen extends ConsumerStatefulWidget {
  /// Pre-filled text (e.g. from voice search on the home bar).
  final String? initialQuery;
  const SearchScreen({super.key, this.initialQuery});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _searchFocused = false;
  String _query = '';
  Timer? _debounce;
  Timer? _logTimer;
  String _lastLogged = '';
  List<String> _history = [];
  _SourceFilter _source = _SourceFilter.all;
  SearchFilters _filters = const SearchFilters();
  SearchSort _sort = SearchSort.best;

  // Results are computed in the catalogue worker and only replaced when the
  // newest request returns (old answers are ignored).
  String _searchSig = '';
  int _searchSeq = 0;
  SearchResult _result = const SearchResult();

  void _resetResults() {
    _searchSig = '';
    _searchSeq++;
    _result = const SearchResult();
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) setState(() => _searchFocused = _focus.hasFocus);
    });
    SearchHistory.load().then((l) {
      if (mounted) setState(() => _history = l);
    });
    final q = widget.initialQuery?.trim() ?? '';
    if (q.isNotEmpty) {
      _ctrl.text = q;
      _setQuery(q, commit: true);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _logTimer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ───────────────────────── query handling ─────────────────────────

  /// Sets the searched text. [commit] = the person pressed search / tapped a suggestion:
  /// it goes into the history and is logged right away instead of after a pause.
  void _setQuery(String q, {bool commit = false}) {
    final t = q.trim();
    setState(() => _query = t);
    _logTimer?.cancel();
    if (t.isEmpty) {
      _resetResults();
      return;
    }
    if (commit) {
      SearchHistory.add(t).then((l) {
        if (mounted) setState(() => _history = l);
      });
      _logTimer = Timer(const Duration(milliseconds: 400), _flushLog);
    } else {
      _logTimer = Timer(const Duration(milliseconds: 1500), _flushLog);
    }
  }

  /// Tells the database which words people search, so the admin sees what is missing.
  void _flushLog() {
    if (!mounted || _query.isEmpty || _query == _lastLogged) return;
    final cfg = ref.read(searchConfigProvider).valueOrNull ?? const SearchConfig();
    if (!cfg.logSearches) return;
    _lastLogged = _query;
    SearchLog.log(_query, _result.hits.length);
  }

  void _onQueryChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      _logTimer?.cancel();
      setState(() {
        _query = '';
        _resetResults();
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) _setQuery(v);
    });
  }

  void _useText(String t) {
    _ctrl.text = t;
    _ctrl.selection = TextSelection.collapsed(offset: t.length);
    _setQuery(t, commit: true);
    _focus.unfocus();
  }

  Future<void> _voice() async {
    final lang = ref.read(languageProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final text = await VoiceSearchService.listen(lang: lang, prompt: L10n.get('voice_prompt', lang));
      if (text == null || !mounted) return;
      _ctrl.text = text;
      _setQuery(text, commit: true);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(L10n.get('voice_missing', lang))));
    }
  }

  // ───────────────────────── search ─────────────────────────

  /// Sends one query to the catalogue worker. The big lists already live there,
  /// so the UI only receives the small result list back.
  void _requestSearch(
    String sig,
    SearchConfig cfg,
    List<AppModel> store,
    Set<String> installed,
  ) {
    if (sig == _searchSig) return;
    _searchSig = sig;
    final seq = ++_searchSeq;
    final query = _query;
    final source = _source;
    final filters = _filters;
    final sort = _sort;
    unawaited(() async {
      try {
        final result = await CatalogHub.search(
          query,
          store,
          cfg,
          source: source.index,
          filters: filters,
          sort: sort,
          installed: installed,
        );
        if (!mounted || seq != _searchSeq) return;
        setState(() => _result = result);
      } catch (_) {
        // A search problem must never crash the screen.
        if (!mounted || seq != _searchSeq) return;
        setState(() => _result = const SearchResult());
      }
    }());
  }

  bool _loading(AsyncValue<List<AppModel>> store, CatalogStatus status) {
    switch (_source) {
      case _SourceFilter.store:
        return store.isLoading;
      case _SourceFilter.orion:
        return status.orionBusy;
      case _SourceFilter.fdroid:
        return status.fdBusy;
      case _SourceFilter.all:
        return store.isLoading || status.busy;
    }
  }

  String _sortLabel(SearchSort s) {
    switch (s) {
      case SearchSort.best:
        return ref.tr('sort_best');
      case SearchSort.rating:
        return ref.tr('sort_rating');
      case SearchSort.newest:
        return ref.tr('sort_newest');
      case SearchSort.name:
        return ref.tr('sort_name');
    }
  }

  // ───────────────────────── build ─────────────────────────

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(searchConfigProvider).valueOrNull ?? const SearchConfig();
    final storeA = ref.watch(appsProvider);
    final store = storeA.valueOrNull ?? const <AppModel>[];
    final installed = ref.watch(installedSnapshotProvider).valueOrNull?.keys.toSet() ?? const <String>{};
    final status = ref.watch(catalogStatusProvider);
    final version = ref.watch(catalogVersionProvider);
    final loading = _loading(storeA, status);

    final hits = _query.isEmpty ? const <SearchHit>[] : _result.hits;
    if (_query.isNotEmpty) {
      final installedKey = Object.hashAll(installed.toList()..sort());
      final sig = '$_query|${_source.index}|${_filters.minRating}|${_filters.category}|'
          '${_filters.noAds}|${_filters.hideInstalled}|${_sort.index}|${store.length}|'
          '$installedKey|$version|${status.orionCount}|${status.fdCount}|'
          '${cfg.fuzzy}|${cfg.searchDescriptions}|${cfg.maxResults}|'
          '${cfg.synonyms.length}|${cfg.showSuggestions}';
      _requestSearch(sig, cfg, store, installed);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              _header(cfg, store),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  children: [
                    _chip('All', _SourceFilter.all),
                    _chip('Store', _SourceFilter.store),
                    if (ref.watch(orionEnabledProvider)) _chip('Open source', _SourceFilter.orion),
                    if (ref.watch(fdroidEnabledProvider)) _chip('F-Droid', _SourceFilter.fdroid),
                  ],
                ),
              ),
              Expanded(
                child: _query.isEmpty
                    ? _idle(cfg)
                    : hits.isEmpty
                        ? (loading ? _skeleton() : _none())
                        : _results(hits, loading, installed),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(SearchConfig cfg, List<AppModel> store) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => context.safeBack(),
            icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          ),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Pal.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: _searchFocused ? Pal.accent : Pal.soft,
                  width: _searchFocused ? 1.6 : 1,
                ),
                boxShadow: _searchFocused
                    ? [
                        BoxShadow(
                          color: Pal.accent.withOpacity(.18),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : const [],
              ),
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                style: TextStyle(color: Pal.ink, fontSize: 15.5),
                decoration: InputDecoration(
                  // The global theme sets filled:true with a white fill. With
                  // InputBorder.none (zero corner radius) that fill paints as a
                  // square rectangle poking out of our rounded container.
                  // Turn it off so only the AnimatedContainer draws a surface.
                  filled: false,
                  fillColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  prefixIcon: Icon(Icons.search_rounded, color: Pal.sub, size: 22),
                  prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 0),
                  hintText: cfg.hint.isNotEmpty ? cfg.hint : ref.tr('search_hint'),
                  hintStyle: TextStyle(color: Pal.mute, fontSize: 15),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_ctrl.text.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _ctrl.clear();
                            _logTimer?.cancel();
                            setState(() {
                              _query = '';
                              _resetResults();
                            });
                            _focus.requestFocus();
                          },
                          icon: Icon(Icons.close_rounded, size: 20, color: Pal.mute),
                        ),
                      IconButton(
                        tooltip: L10n.get('voice_prompt', ref.read(languageProvider)),
                        onPressed: _voice,
                        icon: Icon(Icons.mic_none_rounded, size: 22, color: Pal.sub),
                      ),
                    ],
                  ),
                ),
                onChanged: (v) {
                  setState(() {});
                  _onQueryChanged(v);
                },
                onSubmitted: (v) {
                  if (v.trim().isEmpty) return;
                  _debounce?.cancel();
                  _setQuery(v, commit: true);
                },
              ),
            ),
          ),
          IconButton(
            tooltip: ref.tr('search_filters'),
            onPressed: () => _openFilters(store),
            icon: Badge(
              isLabelVisible: _filters.count > 0,
              label: Text('${_filters.count}'),
              child: Icon(Icons.tune_rounded, color: _filters.isActive ? Pal.accentText : Pal.sub),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── before typing ─────────────────────────

  Widget _idle(SearchConfig cfg) {
    final tr = ref.tr;
    final trending = cfg.showTrending ? (ref.watch(trendingSearchesProvider).valueOrNull ?? const <String>[]) : const <String>[];
    final List<Suggestion> forYou = cfg.showSuggestions ? ref.watch(forYouProvider) : const <Suggestion>[];

    if (trending.isEmpty && _history.isEmpty && forYou.isEmpty) {
      return EmptyView(message: tr('search_type'), icon: Icons.search_rounded);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (trending.isNotEmpty) ...[
          _title(tr('search_trending'), icon: Icons.trending_up_rounded),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in trending)
                ActionChip(
                  label: Text(w),
                  labelStyle: TextStyle(fontSize: 13, color: Pal.ink, fontWeight: FontWeight.w600),
                  backgroundColor: Pal.surface,
                  side: BorderSide(color: Pal.soft),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _useText(w),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],
        if (_history.isNotEmpty) ...[
          Row(
            children: [
              Expanded(child: _title(tr('search_recent'), icon: Icons.history_rounded)),
              TextButton(
                onPressed: () async {
                  await SearchHistory.clear();
                  if (mounted) setState(() => _history = []);
                },
                child: Text(tr('clear_all')),
              ),
            ],
          ),
          for (final h in _history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.history_rounded, color: Pal.sub, size: 22),
              title: Text(h, style: TextStyle(color: Pal.ink, fontSize: 15)),
              onTap: () => _useText(h),
              trailing: IconButton(
                tooltip: tr('search_remove'),
                icon: Icon(Icons.close_rounded, size: 18, color: Pal.mute),
                onPressed: () async {
                  final l = await SearchHistory.remove(h);
                  if (mounted) setState(() => _history = l);
                },
              ),
            ),
          const SizedBox(height: 10),
        ],
        if (forYou.isNotEmpty)
          SuggestionShelf(
            title: tr('search_browse'),
            items: forYou.take(10).toList(),
            from: 'search',
            horizontalInset: 0,
          ),
      ],
    );
  }

  Widget _title(String t, {IconData? icon}) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 18, color: Pal.sub), const SizedBox(width: 6)],
            Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: Pal.ink)),
          ],
        ),
      );

  // ───────────────────────── results ─────────────────────────

  Widget _skeleton() => ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: 6,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, __) => const FdroidSkeletonRow(),
      );

  Widget _none() {
    final tr = ref.tr;
    // Suggestions were computed in the same worker call as the (empty) result.
    final dym = _result.suggestions;
    final restricted = _filters.isActive || _source != _SourceFilter.all;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 24),
      children: [
        const Center(child: DsIconBadge(Icons.search_off_rounded)),
        const SizedBox(height: Sp.lg),
        Text(
          L10n.format(tr('search_none'), [_query]),
          textAlign: TextAlign.center,
          style: Ty.subtitle.copyWith(color: Pal.sub, fontSize: 15),
        ),
        if (dym.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(tr('search_dym'), textAlign: TextAlign.center, style: Ty.small.copyWith(fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in dym)
                ActionChip(
                  label: Text(d),
                  labelStyle: TextStyle(color: Pal.accentText, fontWeight: FontWeight.w700),
                  backgroundColor: Pal.surface,
                  side: BorderSide(color: Pal.accentText.withOpacity(0.5)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  onPressed: () => _useText(d),
                ),
            ],
          ),
        ],
        if (restricted) ...[
          const SizedBox(height: 14),
          Center(
            child: TextButton.icon(
              onPressed: () => setState(() {
                _filters = const SearchFilters();
                _source = _SourceFilter.all;
              }),
              icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
              label: Text(tr('search_clear_filters')),
            ),
          ),
        ],
      ],
    );
  }

  Widget _results(List<SearchHit> hits, bool loading, Set<String> installed) {
    final tr = ref.tr;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      cacheExtent: 200,
      addAutomaticKeepAlives: false,
      itemCount: hits.length + 1 + (loading ? 1 : 0),
      separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 2 : 10),
      itemBuilder: (_, i) {
        if (i == 0) {
          return Row(
            children: [
              Expanded(
                child: Text(
                  L10n.format(tr('search_results'), ['${hits.length}']),
                  style: TextStyle(color: Pal.mute, fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              PopupMenuButton<SearchSort>(
                tooltip: tr('search_sort'),
                initialValue: _sort,
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (_) => [
                  for (final s in SearchSort.values) PopupMenuItem(value: s, child: Text(_sortLabel(s))),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_vert_rounded, size: 18, color: Pal.sub),
                      const SizedBox(width: 4),
                      Text(_sortLabel(_sort), style: TextStyle(color: Pal.sub, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        final k = i - 1;
        if (k >= hits.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          );
        }
        return _row(hits[k], installed);
      },
    );
  }

  Widget _chip(String label, _SourceFilter f) {
    final sel = _source == f;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: sel,
        label: Text(label),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
          color: sel ? Colors.white : Pal.sub,
        ),
        selectedColor: Pal.accent,
        backgroundColor: Pal.surface,
        checkmarkColor: Colors.white,
        side: BorderSide(color: sel ? Pal.accent : Pal.soft, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        onSelected: (_) => setState(() => _source = f),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  /// The app name with the part that matched the search drawn in the accent colour.
  Widget _name(SearchHit hit, Color color) {
    final name = hit.app.name;
    const base = TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
    final marks = [for (final m in hit.marks) if (m.$1 >= 0 && m.$2 <= name.length && m.$1 < m.$2) m];
    if (marks.isEmpty) {
      return Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: base.copyWith(color: color));
    }
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in marks) {
      if (m.$1 < at) continue;
      if (m.$1 > at) spans.add(TextSpan(text: name.substring(at, m.$1)));
      spans.add(TextSpan(
        text: name.substring(m.$1, m.$2),
        style: TextStyle(color: Pal.accentText, fontWeight: FontWeight.w900),
      ));
      at = m.$2;
    }
    if (at < name.length) spans.add(TextSpan(text: name.substring(at)));
    return Text.rich(
      TextSpan(style: base.copyWith(color: color), children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _row(SearchHit hit, Set<String> installed) {
    final app = hit.app;
    final box = ref.watch(appBoxProvider).valueOrNull ?? const AppBoxConfig();
    final source = app.isFdroid
        ? 'F-Droid'
        : app.isOrion
            ? 'Open source'
            : 'Store';
    final sourceColor = app.isFdroid
        ? const Color(0xFF5A9E6F)
        : app.isOrion
            ? const Color(0xFF6B8CFF)
            : Pal.accent;
    final isInstalled = app.packageName.isNotEmpty && installed.contains(app.packageName);

    // the admin's "App box" look (corners, colour, border, shadow) carries over to search rows
    final custom = box.custom;
    final radius = BorderRadius.circular(custom ? box.cardRadius.clamp(8.0, 28.0).toDouble() : 16);
    final logoRadius = custom ? (box.logoRadiusPx * 48 / box.logoSize).clamp(0.0, 24.0).toDouble() : 12.0;
    final gradient = custom && box.cardColor2 != null
        ? LinearGradient(colors: [box.cardColor ?? Pal.surface, box.cardColor2!])
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: custom && box.shadow == 'none'
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(custom && box.shadow == 'strong' ? 0.14 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: gradient != null ? Colors.transparent : (custom ? (box.cardColor ?? Pal.surface) : Pal.surface),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: custom && box.borderWidth > 0
              ? BorderSide(color: box.borderColor ?? Pal.soft, width: box.borderWidth)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            _flushLog();
            SearchHistory.add(_query);
            context.push('/app/${app.id}');
          },
          child: Ink(
            decoration: BoxDecoration(gradient: gradient),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(logoRadius),
                  child: app.logo.startsWith('http')
                      ? AppIcon(url: app.logo, size: 48, radius: logoRadius)
                      : Container(width: 48, height: 48, color: Pal.soft, child: const Icon(Icons.android)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _name(hit, custom ? (box.nameColor ?? Pal.ink) : Pal.ink),
                      const SizedBox(height: 2),
                      DeveloperNameText(app, style: TextStyle(fontSize: 12, color: Pal.sub)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: sourceColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              source,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: sourceColor),
                            ),
                          ),
                          if (isInstalled) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.check_circle_rounded, size: 14, color: Pal.success),
                            const SizedBox(width: 2),
                            Text(ref.tr('search_installed'),
                                style: TextStyle(fontSize: 12, color: Pal.success, fontWeight: FontWeight.w600)),
                          ],
                          if (app.category.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                app.category,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: Pal.mute),
                              ),
                            ),
                          ],
                          if (app.rating > 0) ...[
                            const SizedBox(width: 8),
                            Icon(Icons.star_rounded, size: 13, color: Pal.star),
                            const SizedBox(width: 2),
                            Text(app.rating.toStringAsFixed(1), style: TextStyle(fontSize: 11.5, color: Pal.sub)),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Pal.mute),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── filter sheet ─────────────────────────

  Future<void> _openFilters(List<AppModel> store) async {
    // the categories that actually exist, most common first
    final counts = <String, int>{};
    for (final a in store) {
      final c = a.category.trim();
      if (c.isNotEmpty) counts[c] = (counts[c] ?? 0) + 1;
    }
    final cats = (counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!))).take(18).toList();
    var f = _filters;
    var sort = _sort;

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Pal.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheet) {
          Widget chip(String label, bool sel, VoidCallback onTap) => ChoiceChip(
                label: Text(label),
                selected: sel,
                onSelected: (_) => setSheet(onTap),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  color: sel ? Colors.white : Pal.sub,
                ),
                selectedColor: Pal.accent,
                backgroundColor: Pal.soft.withOpacity(0.5),
                checkmarkColor: Colors.white,
                side: BorderSide(color: sel ? Pal.accent : Pal.soft),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                visualDensity: VisualDensity.compact,
              );
          Widget label(String t) => Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Text(t, style: TextStyle(fontWeight: FontWeight.w800, color: Pal.ink)),
              );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(color: Pal.soft, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 12),
                Text(ref.tr('search_filters'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Pal.ink)),
                label(ref.tr('search_sort')),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final s in SearchSort.values) chip(_sortLabel(s), sort == s, () => sort = s),
                  ],
                ),
                label(ref.tr('search_min_rating')),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    chip(ref.tr('search_any'), f.minRating == 0, () => f = f.copyWith(minRating: 0)),
                    for (final r in const [3.0, 3.5, 4.0, 4.5])
                      chip('${r.toStringAsFixed(r == r.roundToDouble() ? 0 : 1)}★+', f.minRating == r,
                          () => f = f.copyWith(minRating: r)),
                  ],
                ),
                if (cats.isNotEmpty) ...[
                  label(ref.tr('search_category')),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      chip(ref.tr('search_all_cats'), f.category.isEmpty, () => f = f.copyWith(category: '')),
                      for (final c in cats) chip(c, f.category == c, () => f = f.copyWith(category: c)),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ref.tr('search_no_ads'), style: TextStyle(color: Pal.ink, fontSize: 14.5)),
                  value: f.noAds,
                  onChanged: (v) => setSheet(() => f = f.copyWith(noAds: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(ref.tr('search_hide_installed'), style: TextStyle(color: Pal.ink, fontSize: 14.5)),
                  value: f.hideInstalled,
                  onChanged: (v) => setSheet(() => f = f.copyWith(hideInstalled: v)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setSheet(() {
                          f = const SearchFilters();
                          sort = SearchSort.best;
                        }),
                        child: Text(ref.tr('search_reset')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sheet, true),
                        child: Text(ref.tr('search_apply')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    if (applied == true && mounted) {
      setState(() {
        _filters = f;
        _sort = sort;
      });
    }
  }
}
