import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/services/search_history.dart';
import '../../../../core/services/voice_search_service.dart';
import '../../../../core/utils/providers.dart';
import '../../../../core/utils/safe_back.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_icon.dart';
import '../../../../widgets/developer_name_text.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../fdroid/presentation/widgets/fdroid_feed.dart';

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
  String _query = '';
  Timer? _debounce;
  List<String> _history = [];
  _SourceFilter _filter = _SourceFilter.all;

  @override
  void initState() {
    super.initState();
    SearchHistory.load().then((l) {
      if (mounted) setState(() => _history = l);
    });
    final q = widget.initialQuery?.trim() ?? '';
    if (q.isNotEmpty) {
      _ctrl.text = q;
      _query = q;
      SearchHistory.add(q).then((l) {
        if (mounted) setState(() => _history = l);
      });
    } else {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _voice() async {
    final lang = ref.read(languageProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final text = await VoiceSearchService.listen(
          lang: lang, prompt: L10n.get('voice_prompt', lang));
      if (text == null || !mounted) return;
      _ctrl.text = text;
      setState(() => _query = text);
      final l = await SearchHistory.add(text);
      if (mounted) setState(() => _history = l);
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(L10n.get('voice_missing', lang))));
    }
  }

  void _onQueryChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _query = v.trim());
    });
  }

  int _score(AppModel a, String q) {
    final name = a.name.toLowerCase();
    final dev = a.developer.toLowerCase();
    final pkg = a.packageName.toLowerCase();
    final cat = a.category.toLowerCase();
    var s = 0;
    if (name == q) {
      s = 1000;
    } else if (name.startsWith(q)) {
      s = 800;
    } else if (name.contains(q)) {
      s = 500;
    } else if (pkg.contains(q)) {
      s = 300;
    } else if (dev.contains(q)) {
      s = 200;
    } else if (cat.contains(q)) {
      s = 100;
    }
    if (a.isFeatured) s += 15;
    if (a.isPopular) s += 8;
    if (a.rating >= 4.0) s += 5;
    if (!a.isFdroid && !a.isOrion) s += 3;
    if (a.isOrion) s += 2;
    return s;
  }

  bool _matches(AppModel a, String q) {
    final name = a.name.toLowerCase();
    final dev = a.developer.toLowerCase();
    final pkg = a.packageName.toLowerCase();
    final cat = a.category.toLowerCase();
    return name.contains(q) ||
        dev.contains(q) ||
        pkg.contains(q) ||
        cat.contains(q);
  }

  List<AppModel> _searchAll(String q) {
    final store = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
    final orion = ref.watch(orionAppsProvider).valueOrNull ?? const <AppModel>[];
    final fd = ref.watch(fdroidAppsProvider).valueOrNull ?? const <AppModel>[];

    Iterable<AppModel> srcStore = store;
    Iterable<AppModel> srcOrion = orion;
    Iterable<AppModel> srcFd = fd;

    switch (_filter) {
      case _SourceFilter.store:
        srcOrion = const [];
        srcFd = const [];
      case _SourceFilter.orion:
        srcStore = const [];
        srcFd = const [];
      case _SourceFilter.fdroid:
        srcStore = const [];
        srcOrion = const [];
      case _SourceFilter.all:
        break;
    }

    final hits = <AppModel>[
      ...srcStore.where((a) => _matches(a, q)),
      ...srcOrion.where((a) => _matches(a, q)).take(60),
      ...srcFd.where((a) => _matches(a, q)).take(100),
    ];

    final byPkg = <String, AppModel>{};
    for (final a in hits) {
      final key = a.packageName.trim().toLowerCase();
      if (key.isEmpty) {
        byPkg['id:${a.id}'] = a;
        continue;
      }
      final existing = byPkg[key];
      if (existing == null || _sourceRank(a) < _sourceRank(existing)) {
        byPkg[key] = a;
      }
    }

    final list = byPkg.values.toList()
      ..sort((a, b) {
        final sa = _score(a, q);
        final sb = _score(b, q);
        if (sa != sb) return sb.compareTo(sa);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    return list.take(120).toList();
  }

  int _sourceRank(AppModel a) {
    if (a.isFdroid) return 2;
    if (a.isOrion) return 1;
    return 0;
  }

  bool get _anySourceLoading {
    final storeLoading = ref.watch(appsProvider).isLoading;
    final orionLoading = ref.watch(orionAppsProvider).isLoading;
    final fdLoading = ref.watch(fdroidAppsProvider).isLoading;
    switch (_filter) {
      case _SourceFilter.store:
        return storeLoading;
      case _SourceFilter.orion:
        return orionLoading;
      case _SourceFilter.fdroid:
        return fdLoading;
      case _SourceFilter.all:
        return storeLoading || orionLoading || fdLoading;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.tr;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                child: Row(
                  children: [
                    IconButton(tooltip: 'Back', 
                      onPressed: () => context.safeBack(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: Pal.surface,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: TextField(
                          controller: _ctrl,
                          focusNode: _focus,
                          textInputAction: TextInputAction.search,
                          style: TextStyle(color: Pal.ink, fontSize: 15.5),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            hintText: ref.tr('search_hint'),
                            hintStyle: TextStyle(color: Pal.mute, fontSize: 15),
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 12),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_ctrl.text.isNotEmpty)
                                  IconButton(
                                    tooltip: 'Clear',
                                    onPressed: () {
                                      _ctrl.clear();
                                      setState(() => _query = '');
                                      _focus.requestFocus();
                                    },
                                    icon: Icon(Icons.close_rounded,
                                        size: 20, color: Pal.mute),
                                  ),
                                IconButton(
                                  tooltip: L10n.get(
                                      'voice_prompt', ref.read(languageProvider)),
                                  onPressed: _voice,
                                  icon: Icon(Icons.mic_none_rounded,
                                      size: 22, color: Pal.sub),
                                ),
                              ],
                            ),
                          ),
                          onChanged: (v) {
                            setState(() {});
                            _onQueryChanged(v);
                          },
                          onSubmitted: (v) {
                            final t = v.trim();
                            if (t.isEmpty) return;
                            setState(() => _query = t);
                            SearchHistory.add(t).then((l) {
                              if (mounted) setState(() => _history = l);
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  children: [
                    _chip('All', _SourceFilter.all),
                    _chip('Store', _SourceFilter.store),
                    _chip('Open source', _SourceFilter.orion),
                    _chip('F-Droid', _SourceFilter.fdroid),
                  ],
                ),
              ),

              Expanded(
                child: Builder(
                  builder: (context) {
                    if (_query.isEmpty) {
                      if (_history.isEmpty) {
                        return EmptyView(message: tr('search_type'));
                      }
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  tr('search_recent'),
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Pal.ink),
                                ),
                              ),
                              TextButton(
                                onPressed: () async {
                                  await SearchHistory.clear();
                                  if (mounted) setState(() => _history = []);
                                },
                                child: Text(tr('clear_all')),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          for (final h in _history)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.history_rounded,
                                  color: Pal.sub, size: 22),
                              title: Text(h,
                                  style: TextStyle(
                                      color: Pal.ink, fontSize: 15)),
                              trailing: Icon(Icons.north_west_rounded,
                                  size: 18, color: Pal.mute),
                              onTap: () {
                                _ctrl.text = h;
                                _ctrl.selection = TextSelection.collapsed(
                                    offset: h.length);
                                setState(() => _query = h);
                                SearchHistory.add(h).then((l) {
                                  if (mounted) setState(() => _history = l);
                                });
                              },
                            ),
                        ],
                      );
                    }

                    final results = _searchAll(_query.toLowerCase());

                    if (results.isEmpty) {
                      if (_anySourceLoading) {
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                          itemCount: 6,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, __) => const FdroidSkeletonRow(),
                        );
                      }
                      return EmptyView(
                          message: L10n.format(tr('search_none'), [_query]));
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: results.length + (_anySourceLoading ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        if (i >= results.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          );
                        }
                        return _row(results[i]);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, _SourceFilter f) {
    final sel = _filter == f;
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
        onSelected: (_) => setState(() => _filter = f),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }

  Widget _row(AppModel app) {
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

    return Material(
      color: Pal.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          SearchHistory.add(_query);
          context.push('/app/${app.id}');
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: app.logo.startsWith('http')
                    ? AppIcon(url: app.logo, size: 48, radius: 12)
                    : Container(
                        width: 48,
                        height: 48,
                        color: Pal.soft,
                        child: const Icon(Icons.android),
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
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    DeveloperNameText(
                      app,
                      style: TextStyle(fontSize: 12, color: Pal.sub),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: sourceColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            source,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: sourceColor,
                            ),
                          ),
                        ),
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
                          const Icon(Icons.star_rounded,
                              size: 13, color: Color(0xFFFFB800)),
                          const SizedBox(width: 2),
                          Text(
                            app.rating.toStringAsFixed(1),
                            style: TextStyle(fontSize: 11.5, color: Pal.sub),
                          ),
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
    );
  }
}
