import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/utils/providers.dart';
import '../data/models/banner_model.dart';

import '../core/state/perf_settings.dart';
import '../data/models/app_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart'
    show OrionImage, OrionTint, SpringTap, orionBlob;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'smart_image.dart';

/// One card of the main banner carousel.
/// [app] set  -> "featured app" card (icon, name, screenshots on its own colour)
/// [app] null -> plain picture banner uploaded by the admin ([imageUrl]).
class HeroItem {
  final AppModel? app;
  final String imageUrl;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// A paid-for (auction) banner: always the picture the winner made, with a small "Sponsored" tag.
  final bool sponsored;
  const HeroItem(
      {this.app,
      this.imageUrl = '',
      this.title = '',
      this.subtitle = '',
      this.sponsored = false,
      this.onTap});
}

/// Main DarkStore banner: same look and motion as the Orion hero (peeking
/// neighbours, parallax, auto-advance that pauses while touched, pill dots).
class AppHeroCarousel extends StatefulWidget {
  final List<HeroItem> items;
  const AppHeroCarousel({super.key, required this.items});

  @override
  State<AppHeroCarousel> createState() => _AppHeroCarouselState();
}

class _AppHeroCarouselState extends State<AppHeroCarousel> {
  PageController? _pc;
  double _fraction = .92;
  Timer? _timer;
  DateTime _touched = DateTime.fromMillisecondsSinceEpoch(0);
  int _page = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _pc?.dispose();
    super.dispose();
  }

  void _ensure(double width) {
    final f = width >= 600 ? (480 / width) : .92;
    if (_pc != null && f == _fraction) return;
    _pc?.dispose();
    _fraction = f;
    _pc = PageController(viewportFraction: f, initialPage: _page);
    _timer?.cancel();
    if (widget.items.length > 1 && !PerfSettings.calm) {
      _timer = Timer.periodic(const Duration(milliseconds: 5500), (_) {
        if (PerfSettings.calm) return;
        final c = _pc;
        final n = widget.items.length;
        if (c == null || !c.hasClients || !mounted || n < 2) return;
        if (DateTime.now().difference(_touched).inSeconds < 6) return;
        c.animateToPage((_page + 1) % n,
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeInOutCubic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    if (_page >= items.length) _page = 0;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LayoutBuilder(builder: (context, box) {
        _ensure(box.maxWidth);
        final pc = _pc!;
        return Column(children: [
          SizedBox(
            height: 176,
            child: NotificationListener<UserScrollNotification>(
              onNotification: (n) {
                _touched = DateTime.now();
                return false;
              },
              child: PageView.builder(
                controller: pc,
                itemCount: items.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) => AnimatedBuilder(
                  animation: pc,
                  builder: (_, __) {
                    final page = pc.hasClients && pc.position.haveDimensions
                        ? (pc.page ?? _page.toDouble())
                        : _page.toDouble();
                    final off = (i - page).clamp(-1.0, 1.0);
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: RepaintBoundary(
                        child: items[i].app != null
                            ? _AppHeroCard(item: items[i], offset: off)
                            : _ImageHeroCard(item: items[i], offset: off),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (items.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var k = 0; k < items.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: k == _page ? 22 : 6,
                    decoration: BoxDecoration(
                      color: k == _page ? Pal.accent : Pal.line,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
              ]),
            ),
        ]);
      }),
    );
  }
}

/// Featured app on its own icon-derived colour, screenshots fanned out and
/// drifting at parallax depth while paging (same card as the Orion hero).
class _AppHeroCard extends StatelessWidget {
  final HeroItem item;
  final double offset;
  const _AppHeroCard({required this.item, required this.offset});

  @override
  Widget build(BuildContext context) {
    final app = item.app!;
    final shots = app.screenshots.take(2).toList();
    final sub = item.subtitle.isNotEmpty
        ? item.subtitle
        : [app.category, app.developer].where((e) => e.isNotEmpty).join(' · ');
    return OrionTint(
      url: app.logo,
      builder: (context, bg0, fg0) {
        final bg = bg0 ?? Pal.tint;
        final fg = fg0 ?? Pal.ink;
        Widget shot(String u, {required double rot, required Offset at}) =>
            Transform.translate(
              offset: at,
              child: Transform.rotate(
                angle: rot * math.pi / 180,
                child: Container(
                  width: 92,
                  height: 180,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 6,
                          offset: Offset(0, 3))
                    ],
                  ),
                  child: OrionImage(
                      url: u,
                      name: app.name,
                      width: 92,
                      height: 180,
                      radius: 16,
                      px: 400),
                ),
              ),
            );
        return Transform.scale(
          scale: 1 - offset.abs() * .07,
          child: SpringTap(
            radius: BorderRadius.circular(28),
            onTap: item.onTap ?? () => context.push('/app/${app.id}'),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOut,
              clipBehavior: Clip.antiAlias,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
              child: Stack(children: [
                Positioned(
                  right: -48,
                  bottom: -64,
                  child: Transform.translate(
                    offset: Offset(offset * 90, 0),
                    child: Transform.rotate(
                      angle: offset * 40 * math.pi / 180,
                      child: Container(
                        width: 190,
                        height: 190,
                        decoration: ShapeDecoration(
                            color: fg.withOpacity(.08),
                            shape: orionBlob(12, inner: .9)),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 18,
                  bottom: -40,
                  child: Transform.translate(
                    offset: Offset(offset * 64, 0),
                    child: shots.isEmpty
                        ? Transform.translate(
                            offset: const Offset(-12, -52),
                            child: Transform.rotate(
                              angle: -10 * math.pi / 180,
                              child: AppIcon(
                                  url: app.logo,
                                  size: 96,
                                  radius: 24,
                                  name: app.name),
                            ),
                          )
                        : SizedBox(
                            width: shots.length > 1 ? 150 : 92,
                            height: 180,
                            child: Stack(clipBehavior: Clip.none, children: [
                              if (shots.length > 1)
                                shot(shots[0], rot: -7, at: const Offset(0, 12)),
                              Positioned(
                                right: 0,
                                child: shot(shots.last, rot: 4, at: Offset.zero),
                              ),
                            ]),
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: .56,
                      heightFactor: 1,
                      child: Transform.translate(
                        offset: Offset(-offset * 28, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppIcon(
                                url: app.logo, size: 48, radius: 12, name: app.name),
                            const Spacer(),
                            Text(item.title.isNotEmpty ? item.title : app.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: fg,
                                    fontSize: 21,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: fg.withOpacity(.75), fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Admin picture banner in the same card shape and motion.
class _ImageHeroCard extends StatelessWidget {
  final HeroItem item;
  final double offset;
  const _ImageHeroCard({required this.item, required this.offset});

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: 1 - offset.abs() * .07,
      child: SpringTap(
        radius: BorderRadius.circular(28),
        onTap: item.onTap,
        child: Stack(fit: StackFit.expand, children: [
          SmartImage(item.imageUrl,
              width: double.infinity, height: 176, radius: 28, px: 900),
          if (item.sponsored)
            Positioned(
              left: 14,
              top: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                child: const Text('Sponsored',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          if (item.title.isNotEmpty)
            Positioned(
              left: 18,
              right: 18,
              bottom: item.sponsored && item.subtitle.isNotEmpty ? 28 : 12,
              child: Text(item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                  )),
            ),
          if (item.sponsored && item.subtitle.isNotEmpty)
            Positioned(
              left: 18,
              right: 18,
              bottom: 10,
              child: Text(item.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    shadows: [Shadow(blurRadius: 8, color: Colors.black54)],
                  )),
            ),
        ]),
      ),
    );
  }
}

/// Builds the carousel from the admin banners. It looks up the banner's app
/// itself, so only this widget (not the whole Home) rebuilds when the app
/// catalogue changes.
class HomeHeroBanner extends ConsumerWidget {
  final List<BannerModel> banners;
  final List<AppModel> darkApps;
  final Widget fallback;
  const HomeHeroBanner(
      {super.key,
      required this.banners,
      required this.darkApps,
      required this.fallback});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // banners point to DarkStore apps: no need for the big catalogues here
    final index = {
      for (final a in ref.watch(appsProvider).valueOrNull ?? const <AppModel>[]) a.id: a
    };
    final items = <HeroItem>[];
    for (final b in banners) {
      final target = b.targetType == 'app' ? index[b.targetValue] : null;
      Future<void> open() async {
        if (b.targetType == 'app' && b.targetValue.isNotEmpty) {
          context.push('/app/${b.targetValue}');
        } else if ((b.targetType == 'link' || b.targetType == 'url') &&
            b.targetValue.startsWith('http')) {
          final uri = Uri.parse(b.targetValue);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }
      }

      if (b.id.startsWith('auction_') && b.imageUrl.isNotEmpty) {
        items.add(HeroItem(
            imageUrl: b.imageUrl,
            title: b.title,
            subtitle: b.subtitle,
            sponsored: true,
            onTap: open));
      } else if (target != null) {
        items.add(HeroItem(
            app: target, title: b.title, subtitle: b.subtitle, onTap: open));
      } else if (b.imageUrl.isNotEmpty) {
        items.add(HeroItem(imageUrl: b.imageUrl, title: b.title, onTap: open));
      }
    }
    if (items.isEmpty) {
      for (final a in darkApps.where((a) => a.isFeatured).take(5)) {
        items.add(HeroItem(app: a));
      }
    }
    if (items.isEmpty) return fallback;
    return AppHeroCarousel(items: items);
  }
}
