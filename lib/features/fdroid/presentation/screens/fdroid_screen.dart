import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_card.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/tappable.dart';

/// Browse the free & open-source apps from F-Droid.
class FdroidScreen extends ConsumerStatefulWidget {
  const FdroidScreen({super.key});
  @override
  ConsumerState<FdroidScreen> createState() => _FdroidScreenState();
}

class _FdroidScreenState extends ConsumerState<FdroidScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  String _category = 'All';
  final _scroll = ScrollController();
  List<AppModel> _filtered = const [];
  List<String> _categories = const ['All'];
  Object? _sourceIdentity;
  String _filterKey = '';
  bool _filtering = false;
  int _visibleCount = 40;
  int _filterGeneration = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scroll.hasClients || _filtering) return;
    if (_scroll.position.extentAfter < 700 && _visibleCount < _filtered.length) {
      setState(() => _visibleCount = (_visibleCount + 30).clamp(0, _filtered.length).toInt());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.read(fdroidForceRefreshProvider.notifier).state = true;
    ref.invalidate(fdroidAppsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(fdroidAppsProvider);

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
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                    ),
                    Expanded(
                      child: Text(
                        'F-Droid apps',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Pal.ink),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh catalogue',
                      onPressed: async.isLoading ? null : _refresh,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Pal.surface,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: TextField(
                  controller: _ctrl,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 300), () {
                      if (mounted) {
                        setState(() { _query = v.trim(); _visibleCount = 40; });
                        final current = ref.read(fdroidAppsProvider).valueOrNull;
                        if (current != null) _ensureFilter(current);
                      }
                    });
                  },
                  decoration: const InputDecoration(
                    hintText: 'Search F-Droid apps…',
                    prefixIcon: Icon(Icons.search),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              Expanded(
                child: async.when(
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text(
                            'Loading the F-Droid catalogue…\nThe first load downloads a large file and can take a minute.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  error: (e, _) => ErrorView(message: '$e', onRetry: _refresh),
                  data: _buildList,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _ensureFilter(List<AppModel> apps) {
    final key = '${identityHashCode(apps)}|$_query|$_category';
    if (_sourceIdentity == apps && _filterKey == key) return;
    _sourceIdentity = apps;
    _filterKey = key;
    final generation = ++_filterGeneration;
    _filtering = true;
    compute(_filterFdroidCatalog, <String, Object?>{
      'apps': apps, 'query': _query, 'category': _category,
    }).then((result) {
      if (!mounted || generation != _filterGeneration) return;
      final indices = (result['indices'] as List).cast<int>();
      setState(() {
        _filtered = [for (final i in indices) apps[i]];
        _categories = (result['categories'] as List).cast<String>();
        _visibleCount = 40;
        _filtering = false;
      });
    }).catchError((Object e) {
      if (!mounted || generation != _filterGeneration) return;
      setState(() => _filtering = false);
    });
  }

  Widget _buildList(List<AppModel> apps) {
    _ensureFilter(apps);
    final chips = _categories;
    final results = _filtered;
    if (_filtering) return const Center(child: CircularProgressIndicator());

    return Column(
      children: [
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: chips.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final c = chips[i];
              final sel = c == _category;
              return Tappable(
                radius: BorderRadius.circular(20), selected: sel,
                onTap: () {
                  setState(() { _category = c; _visibleCount = 40; });
                  _ensureFilter(apps);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: sel ? Pal.accent : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    c,
                    style: TextStyle(
                      color: sel ? Colors.white : Pal.sub,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${results.length} apps · showing ${_visibleCount.clamp(0, results.length)}',
                style: TextStyle(color: Pal.sub, fontSize: 12)),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? const EmptyView(message: 'No apps found.')
              : ListView.separated(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                  itemCount: _visibleCount.clamp(0, results.length).toInt() +
                      (results.length > _visibleCount ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    if (i >= _visibleCount) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final app = results[i];
                    return AppCard(
                      app: app,
                      onTap: () => context.push('/app/${app.id}'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}


/// CPU-heavy catalogue filtering runs away from the UI isolate. Return row
/// indices so the main isolate reuses its existing immutable AppModel objects.
Map<String, Object?> _filterFdroidCatalog(Map<String, Object?> args) {
  final apps = (args['apps'] as List).cast<AppModel>();
  final query = (args['query'] as String).trim().toLowerCase();
  final category = args['category'] as String;
  final counts = <String, int>{};
  for (final app in apps) {
    counts[app.category] = (counts[app.category] ?? 0) + 1;
  }
  final categories = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final indices = <int>[];
  for (var i = 0; i < apps.length; i++) {
    final app = apps[i];
    if (category != 'All' && app.category != category) continue;
    if (query.isNotEmpty &&
        !app.name.toLowerCase().contains(query) &&
        !app.packageName.toLowerCase().contains(query) &&
        !app.developer.toLowerCase().contains(query) &&
        !app.description.toLowerCase().contains(query)) continue;
    indices.add(i);
  }
  return {'indices': indices, 'categories': ['All', ...categories]};
}
