import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/state/announce_provider.dart';
import '../../../../core/ui/chrome_controller.dart';
import '../../../../data/models/site_config.dart';
import '../../../../navigation/app_router.dart' show ActiveBranch;
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../../state/sites_providers.dart';
import '../widgets/site_widgets.dart';

/// The Websites tab: websites people shared, with search, categories and likes.
class SitesScreen extends ConsumerStatefulWidget {
  const SitesScreen({super.key});
  @override
  ConsumerState<SitesScreen> createState() => _SitesScreenState();
}

class _SitesScreenState extends ConsumerState<SitesScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    Chrome.registerTop(3, _toTop);
  }

  void _toTop() => Chrome.animateToTop(_scroll);

  @override
  void dispose() {
    Chrome.unregisterTop(3, _toTop);
    _scroll.dispose();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) ref.read(siteQueryProvider.notifier).state = v;
    });
  }

  Future<void> _refresh() async {
    ref.read(siteLikesProvider.notifier).listReloaded();
    ref.invalidate(sitesListProvider);
    try {
      await ref.read(sitesListProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // The tab shell builds every tab at start-up; load nothing until this one is opened.
    if (!ActiveBranch.isActive(context, 3)) return const SizedBox.shrink();

    final cfg = ref.watch(siteConfigProvider).valueOrNull ?? const SiteConfig();
    final list = ref.watch(sitesListProvider);
    final sort = ref.watch(siteSortProvider);
    final cat = ref.watch(siteCategoryProvider);
    final query = ref.watch(siteQueryProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: StoreHeader(
                    onNotifications: () => context.push('/notifications'),
                    onSettings: () => context.push('/settings'),
                    onProfile: () => context.go('/profile'),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.md, Sp.gutter, 0),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Semantics(header: true, child: Text('Websites', style: Ty.display)),
                          const SizedBox(height: 2),
                          Text('Sites shared by the community. Preview, like, visit.', style: Ty.small.copyWith(color: Pal.sub)),
                        ]),
                      ),
                      if (cfg.enabled)
                        FilledButton.icon(
                          onPressed: () => context.push('/site-submit'),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Share'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                            textStyle: Ty.label.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                    ]),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.md, Sp.gutter, Sp.sm),
                    child: TextField(
                      controller: _search,
                      onChanged: _onSearch,
                      textInputAction: TextInputAction.search,
                      style: Ty.body,
                      decoration: InputDecoration(
                        hintText: 'Search websites',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: query.isEmpty && _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _search.clear();
                                  ref.read(siteQueryProvider.notifier).state = '';
                                  setState(() {});
                                },
                              ),
                        filled: true,
                        fillColor: Pal.field,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                        border: OutlineInputBorder(borderRadius: Rd.field, borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.gutter),
                      children: [
                        for (final c in ['All', ...kSiteCategories])
                          Padding(
                            padding: const EdgeInsets.only(right: Sp.sm),
                            child: ChoiceChip(
                              label: Text(c),
                              selected: cat == c,
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              selectedColor: Pal.accentFill,
                              labelStyle: Ty.label.copyWith(color: cat == c ? Colors.white : Pal.ink, fontWeight: FontWeight.w700),
                              onSelected: (_) => ref.read(siteCategoryProvider.notifier).state = c,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.xs, Sp.xs, Sp.xs),
                    child: Row(children: [
                      SegmentedButton<SiteSort>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        segments: const [
                          ButtonSegment(value: SiteSort.popular, label: Text('Popular')),
                          ButtonSegment(value: SiteSort.newest, label: Text('New')),
                        ],
                        selected: {sort},
                        onSelectionChanged: (s) => ref.read(siteSortProvider.notifier).state = s.first,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => context.push('/my-sites'),
                        icon: const Icon(Icons.folder_special_outlined, size: 18),
                        label: const Text('My websites'),
                      ),
                    ]),
                  ),
                ),
                ...list.when(
                  loading: () => [
                    const SliverFillRemaining(hasScrollBody: false, child: Center(child: DsSpinner(label: 'Loading websites'))),
                  ],
                  error: (e, _) => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: DsEmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load websites',
                        message: SiteRepository.friendlyError(e),
                        actionLabel: 'Try again',
                        onAction: () => ref.invalidate(sitesListProvider),
                      ),
                    ),
                  ],
                  data: (items) => items.isEmpty
                      ? [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: DsEmptyState(
                              icon: Icons.public_rounded,
                              title: query.isNotEmpty || cat != 'All' ? 'No websites match' : 'No websites yet',
                              message: query.isNotEmpty || cat != 'All'
                                  ? 'Try another word or category.'
                                  : 'Be the first to share your website with DarkStore users.',
                              actionLabel: cfg.enabled && query.isEmpty && cat == 'All' ? 'Share your website' : null,
                              actionIcon: Icons.add_rounded,
                              onAction: () => context.push('/site-submit'),
                            ),
                          ),
                        ]
                      : [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.xs, Sp.gutter, 110),
                            sliver: SliverList.separated(
                              itemCount: items.length,
                              separatorBuilder: (_, __) => const SizedBox(height: Sp.md),
                              itemBuilder: (_, i) => SiteCard(key: ValueKey(items[i].id), site: items[i]),
                            ),
                          ),
                        ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
