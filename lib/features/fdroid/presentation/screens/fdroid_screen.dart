import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/app_card.dart';
import '../../../../widgets/error_view.dart';
import '../../../../widgets/store_scaffold.dart';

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

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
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
                    IconButton(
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
                      if (mounted) setState(() => _query = v.trim());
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

  Widget _buildList(List<AppModel> apps) {
    final counts = <String, int>{};
    for (final a in apps) {
      counts[a.category] = (counts[a.category] ?? 0) + 1;
    }
    final cats = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final chips = ['All', ...cats];

    final q = _query.toLowerCase();
    final results = apps.where((a) {
      if (_category != 'All' && a.category != _category) return false;
      if (q.isEmpty) return true;
      return a.name.toLowerCase().contains(q) ||
          a.packageName.toLowerCase().contains(q) ||
          a.developer.toLowerCase().contains(q) ||
          a.description.toLowerCase().contains(q);
    }).toList();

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
              return GestureDetector(
                onTap: () => setState(() => _category = c),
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
            child: Text('${results.length} apps',
                style: TextStyle(color: Pal.sub, fontSize: 12)),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? const EmptyView(message: 'No apps found.')
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
                  itemCount: results.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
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
