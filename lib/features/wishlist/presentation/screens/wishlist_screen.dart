import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../core/state/premium_providers.dart';
import '../../../../core/state/wishlist_providers.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/ds_app_row.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/ui_kit.dart';
import '../../../../widgets/wishlist_entry.dart';

/// The apps the person saved with the heart. Newest first; swipe a row to take it off (with Undo).
/// The list lives on the phone (see [WishlistNotifier]); apps are looked up fresh each time, so version, icon and
/// "Get" are always current.
class WishlistScreen extends ConsumerStatefulWidget {
  const WishlistScreen({super.key});

  @override
  ConsumerState<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends ConsumerState<WishlistScreen> {
  /// The last list that was fully looked up: shown while a changed list is being looked up again, so a removal
  /// does not flash a spinner.
  List<AppModel> _last = const [];
  bool _everLoaded = false;

  void _say(String text, {String? action, VoidCallback? onAction}) {
    final m = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 4),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ));
  }

  Future<void> _remove(AppModel app) async {
    final notifier = ref.read(wishlistProvider.notifier);
    final at = await notifier.remove(app.id);
    if (!mounted) return;
    _say('Removed ${app.name}',
        action: 'Undo',
        onAction: () {
          notifier.restore(app.id, at);
        });
  }

  Future<void> _clearAll(List<String> ids) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear your wishlist?'),
        content: Text('${ids.length} saved app${ids.length == 1 ? '' : 's'} will be removed from this list.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final notifier = ref.read(wishlistProvider.notifier);
    final before = [...ids];
    await notifier.removeAll(before);
    if (!mounted) return;
    _say('Wishlist cleared', action: 'Undo', onAction: () {
      for (var i = 0; i < before.length; i++) {
        notifier.restore(before[i], i);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ids = ref.watch(wishlistProvider);
    final async = ref.watch(savedAppsProvider(ids));
    if (async.hasValue) {
      _last = async.value ?? const [];
      _everLoaded = true;
    }
    final idSet = ids.toSet();
    final shown = [for (final a in _last) if (idSet.contains(a.id)) a];
    final premium = ref.watch(isPremiumProvider);
    // Saved DarkStore apps that no longer exist (taken down). Apps of other sources are never counted: they come
    // back when their source is switched on or finished loading, and the admin can hide them on purpose.
    final storeLoaded = ref.watch(appsProvider).hasValue;
    final found = {for (final a in async.valueOrNull ?? const <AppModel>[]) a.id};
    final gone = (storeLoaded && async.hasValue)
        ? [for (final id in ids) if (!found.contains(id) && !id.startsWith('orion_') && !id.startsWith('fdroid_')) id]
        : const <String>[];

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  onPressed: () => context.canPop() ? context.pop() : context.go('/apps'),
                  icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                ),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Wishlist', style: Ty.headline),
                  ),
                ),
                if (ids.isNotEmpty)
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    icon: Icon(Icons.more_vert_rounded, color: Pal.sub),
                    onSelected: (v) {
                      if (v == 'clear') _clearAll(ids);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'clear', child: Text('Clear all')),
                    ],
                  ),
              ]),
            ),
            Expanded(child: _body(ids, async, shown, premium, gone)),
          ]),
        ),
      ),
    );
  }

  Widget _body(List<String> ids, AsyncValue<List<AppModel>> async, List<AppModel> shown, bool premium, List<String> gone) {
    if (ids.isEmpty) {
      return DsEmptyState(
        icon: Icons.favorite_border_rounded,
        tone: WishlistEntry.heart,
        title: 'Your wishlist is empty',
        message: 'Tap the heart on any app to save it here for later.',
        actionLabel: 'Browse apps',
        onAction: () => context.go('/apps'),
      );
    }
    if (async.hasError && !_everLoaded) {
      return DsEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load your wishlist',
        message: 'Please check your internet connection and try again.',
        actionLabel: 'Try again',
        onAction: () => ref.invalidate(savedAppsProvider(ids)),
      );
    }
    if (!_everLoaded) return const _WishlistSkeleton();
    return ListView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.only(bottom: Sp.xxxl),
      children: [
        _Summary(count: ids.length, premium: premium),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.lg, Sp.gutter, 0),
            child: Text(
              'Your saved apps are not available right now. They will appear again when their store finishes loading.',
              style: Ty.body.copyWith(color: Pal.sub),
            ),
          ),
        for (final app in shown)
          Dismissible(
            key: ValueKey('wish-${app.id}'),
            direction: DismissDirection.endToStart,
            onDismissed: (_) {
              PerfSettings.tick();
              _remove(app);
            },
            background: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 24),
                decoration: BoxDecoration(color: Pal.danger.withOpacity(.9), borderRadius: BorderRadius.circular(20)),
                child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
              ),
            ),
            child: DsAppRow(
              app: app,
              heroTag: 'wish-${app.id}',
              onTap: () => context.push('/app/${app.id}', extra: 'wish-${app.id}'),
            ),
          ),
        if (gone.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.md, Sp.gutter, 0),
            child: DsCard(
              child: Row(children: [
                Icon(Icons.info_outline_rounded, color: Pal.warning),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Text(
                    '${gone.length} saved app${gone.length == 1 ? ' is' : 's are'} no longer in DarkStore.',
                    style: Ty.small,
                  ),
                ),
                TextButton(
                  onPressed: () => ref.read(wishlistProvider.notifier).removeAll(gone),
                  child: const Text('Remove'),
                ),
              ]),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.lg, Sp.gutter, 0),
          child: Text('Swipe an app to the left to remove it.', textAlign: TextAlign.center, style: Ty.caption),
        ),
      ],
    );
  }
}

/// "3 saved" plus, for free members, how many more fit.
class _Summary extends StatelessWidget {
  final int count;
  final bool premium;
  const _Summary({required this.count, required this.premium});

  @override
  Widget build(BuildContext context) {
    final text = premium
        ? '$count saved'
        : '$count of $kFreeWishlistLimit saved';
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.md),
      child: Row(children: [
        Icon(Icons.favorite_rounded, size: 18, color: WishlistEntry.heart),
        const SizedBox(width: Sp.sm),
        Text(text, style: Ty.subtitle),
        const Spacer(),
        if (!premium && count >= kFreeWishlistLimit - 2)
          TextButton(
            onPressed: () => context.push('/referral'),
            child: const Text('Get unlimited'),
          ),
      ]),
    );
  }
}

class _WishlistSkeleton extends StatelessWidget {
  const _WishlistSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.lg, Sp.gutter, 0),
      children: [
        for (var i = 0; i < 5; i++)
          Container(
            height: 88,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Pal.field, borderRadius: BorderRadius.circular(20)),
          ),
      ],
    );
  }
}
