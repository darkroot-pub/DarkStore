import 'package:flutter/foundation.dart' show ValueListenable;
import '../../../../core/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';
import '../../../../core/utils/providers.dart';
import '../../../../data/models/app_model.dart';
import '../../../../theme/palette.dart';
import '../../../../core/ui/chrome_controller.dart';

/// Scroll controller shared by a feed screen. Re-tapping the tab scrolls the
/// page back to the top:
///  * short distance → a quick eased scroll,
///  * long distance  → a short fade-out, an instant jump, a fade-in.
/// (Flying over thousands of rows would build every one of them and stutter.)
mixin FeedScroll<T extends StatefulWidget> on State<T> {
  final ScrollController feedScroll = ScrollController();
  final ValueNotifier<bool> feedHidden = ValueNotifier<bool>(false);
  int _feedTab = -1;
  bool _toTopBusy = false;

  Future<void> _toTop() async {
    if (_toTopBusy || !feedScroll.hasClients) return;
    final px = feedScroll.position.pixels;
    if (px <= 0) return;
    _toTopBusy = true;
    try {
      if (px < 2200) {
        final ms = (180 + px / 9).round().clamp(220, 420);
        await feedScroll.animateTo(0,
            duration: Duration(milliseconds: ms), curve: Curves.easeOutCubic);
      } else {
        feedHidden.value = true;
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (mounted && feedScroll.hasClients) feedScroll.jumpTo(0);
        feedHidden.value = false;
      }
    } finally {
      _toTopBusy = false;
    }
  }

  void initFeedScroll(int tab) {
    _feedTab = tab;
    Chrome.registerTop(tab, _toTop);
  }

  void disposeFeedScroll() {
    Chrome.unregisterTop(_feedTab, _toTop);
    feedScroll.dispose();
    feedHidden.dispose();
  }
}

/// Fades its child out/in while [hidden] flips (used by [FeedScroll]).
class FeedFade extends StatelessWidget {
  final ValueListenable<bool> hidden;
  final Widget child;
  const FeedFade({super.key, required this.hidden, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hidden,
      child: child,
      builder: (_, h, c) => AnimatedOpacity(
        opacity: h ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: c,
      ),
    );
  }
}

/// Grey animated placeholder shaped like an app row.
class FdroidSkeletonRow extends StatelessWidget {
  const FdroidSkeletonRow({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF2A2F36) : const Color(0xFFE3E8EE);
    final hi = dark ? const Color(0xFF3A414A) : const Color(0xFFF4F7FA);
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(6)),
        );
    return Shimmer.fromColors(
      baseColor: base,
      highlightColor: hi,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Pal.surface, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(14)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(150, 14),
                  const SizedBox(height: 8),
                  bar(220, 11),
                  const SizedBox(height: 8),
                  bar(90, 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lazily built list of F-Droid apps (only the rows on screen are built, no
/// per-row animations, so fast scrolling stays smooth). While the catalogue is
/// still loading it shows shimmer rows.
class SliverFdroidList extends ConsumerWidget {
  final List<AppModel> apps;
  final Widget Function(AppModel app) itemBuilder;
  const SliverFdroidList({
    super.key,
    required this.apps,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(fdroidAppsProvider);

    if (apps.isEmpty) {
      if (async.isLoading) {
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: FdroidSkeletonRow(),
              ),
              childCount: 8,
            ),
          ),
        );
      }
      if (async.hasError) {
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            child: Center(
              child: TextButton.icon(
                onPressed: () => ref.invalidate(fdroidAppsProvider),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(tr('retry_tap')),
              ),
            ),
          ),
        );
      }
      return const SliverToBoxAdapter(child: SizedBox(height: 110));
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (_, i) => Padding(
            key: ValueKey(apps[i].id),
            padding: const EdgeInsets.only(bottom: 10),
            child: itemBuilder(apps[i]),
          ),
          childCount: apps.length,
          findChildIndexCallback: (key) {
            if (key is ValueKey<String>) {
              final i = apps.indexWhere((a) => a.id == key.value);
              return i < 0 ? null : i;
            }
            return null;
          },
          addAutomaticKeepAlives: false,
        ),
      ),
    );
  }
}
