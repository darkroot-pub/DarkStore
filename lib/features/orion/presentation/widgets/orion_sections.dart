import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/state/perf_settings.dart';
import '../../../../data/orion/orion_logic.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../../theme/palette.dart';
import 'orion_motion.dart';
import '../../state/orion_actions.dart';
import '../../state/orion_state.dart';

/// Opens the details page; the icon flies there as a shared element.
void openOrionApp(BuildContext context, OrionApp app, String from) {
  context.push('/app/${app.appId}', extra: _heroTag(from, app.id));
}

String _heroTag(String from, String id) => 'oi|$from|$id';

// ───────────────────────── section title ─────────────────────────────────

class OrionSectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onMore;
  const OrionSectionTitle(this.title, {super.key, this.subtitle, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Pal.ink, fontSize: 21, fontWeight: FontWeight.w800)),
            if (subtitle != null && subtitle!.isNotEmpty)
              Text(subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Pal.sub, fontSize: 13.5)),
          ]),
        ),
        if (onMore != null)
          IconButton.filledTonal(
            onPressed: onMore,
            tooltip: 'See all $title',
            icon: const Icon(Icons.arrow_forward_rounded),
          ),
      ]),
    );
  }
}

// ───────────────────────── tile (grids, swimlanes) ───────────────────────

class OrionAppTile extends StatelessWidget {
  final OrionApp app;
  final String from;
  final double width;
  const OrionAppTile(
      {super.key, required this.app, required this.from, this.width = 100});

  @override
  Widget build(BuildContext context) {
    final featured =
        app.tags.any((t) => t == 'Featured' || t == "Editor's Choice");
    return SizedBox(
      width: width,
      child: SpringTap(
        onTap: () => openOrionApp(context, app, from),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            OrionIcon(
                app: app,
                size: math.min(width - 16, 96),
                state: true,
                heroTag: _heroTag(from, app.id)),
            const SizedBox(height: 8),
            // fixed two-line height: a long name never changes the lane height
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
              child: Text(featured ? 'Featured' : app.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: featured ? Pal.accent : Pal.sub, fontSize: 11.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── hero pager ────────────────────────────────────

class OrionHero extends StatefulWidget {
  final OrionCollection collection;
  const OrionHero({super.key, required this.collection});

  @override
  State<OrionHero> createState() => _OrionHeroState();
}

class _OrionHeroState extends State<OrionHero> {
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
    // tablets and unfolded foldables: keep a phone card's proportions and let
    // the next cards peek in instead of stretching one card edge to edge
    final f = width >= 600 ? (480 / width) : .92;
    if (_pc != null && f == _fraction) return;
    _pc?.dispose();
    _fraction = f;
    _pc = PageController(viewportFraction: f, initialPage: _page);
    _timer?.cancel();
    final n = widget.collection.apps.length;
    if (n > 1) {
      _timer = Timer.periodic(const Duration(milliseconds: 5500), (_) {
        final c = _pc;
        if (c == null || !c.hasClients || !mounted) return;
        if (DateTime.now().difference(_touched).inSeconds < 6) return;
        c.animateToPage((_page + 1) % n,
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeInOutCubic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = widget.collection.apps;
    if (apps.isEmpty) return const SizedBox.shrink();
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
                itemCount: apps.length,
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
                        child: _HeroCard(
                            app: apps[i], from: widget.collection.id, offset: off),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (apps.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var k = 0; k < apps.length; k++)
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
/// drifting at parallax depth while paging.
class _HeroCard extends StatelessWidget {
  final OrionApp app;
  final String from;
  final double offset; // -1..1, positive = page is to the right
  const _HeroCard({required this.app, required this.from, required this.offset});

  @override
  Widget build(BuildContext context) {
    final shots = app.screenshots.take(2).toList();
    return OrionTint(
      url: app.icon,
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
                      BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))
                    ],
                  ),
                  child: OrionImage(
                      url: u, name: app.name, width: 92, height: 180, radius: 16, px: 400),
                ),
              ),
            );
        return Transform.scale(
          scale: 1 - offset.abs() * .07,
          child: SpringTap(
            radius: BorderRadius.circular(28),
            onTap: () => openOrionApp(context, app, from),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOut,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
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
                            color: fg.withOpacity(.08), shape: orionBlob(12, inner: .9)),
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
                              child: OrionIcon(
                                  app: app,
                                  size: 96,
                                  heroTag: null),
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
                            OrionIcon(
                                app: app,
                                size: 48,
                                heroTag: _heroTag(from, app.id)),
                            const Spacer(),
                            Text(app.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: fg,
                                    fontSize: 21,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            Text(
                                [app.category, app.author]
                                    .where((e) => e.isNotEmpty)
                                    .join(' · '),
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

// ───────────────────────── swimlane ──────────────────────────────────────

class OrionSwimlane extends StatelessWidget {
  final OrionCollection collection;
  final void Function(String filter)? onFilter;
  const OrionSwimlane({super.key, required this.collection, this.onFilter});

  @override
  Widget build(BuildContext context) {
    final c = collection;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle(c.title,
            subtitle: c.subtitle,
            onMore: c.filter != null && onFilter != null
                ? () => onFilter!(c.filter!)
                : null),
        SizedBox(
          height: 156,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(500),
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: c.apps.length,
            itemBuilder: (_, i) => RepaintBoundary(
                child: OrionAppTile(app: c.apps[i], from: c.id, width: 100)),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── recommended carousel ──────────────────────────

class OrionRecommended extends StatefulWidget {
  final OrionCollection collection;
  const OrionRecommended({super.key, required this.collection});

  @override
  State<OrionRecommended> createState() => _OrionRecommendedState();
}

class _OrionRecommendedState extends State<OrionRecommended> {
  PageController? _pc;
  double _f = .5;

  @override
  void dispose() {
    _pc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.collection;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle(c.title, subtitle: c.subtitle),
        LayoutBuilder(builder: (context, box) {
          final f = (176 / box.maxWidth).clamp(.3, .7);
          if (_pc == null || f != _f) {
            _pc?.dispose();
            _f = f;
            _pc = PageController(viewportFraction: f);
          }
          final pc = _pc!;
          return SizedBox(
            height: 220,
            child: PageView.builder(
              controller: pc,
              padEnds: false,
              itemCount: c.apps.length,
              itemBuilder: (context, i) => AnimatedBuilder(
                animation: pc,
                builder: (_, __) {
                  final page = pc.hasClients && pc.position.haveDimensions
                      ? (pc.page ?? 0)
                      : 0.0;
                  // Cards shrink slightly toward the edge; the copy stays at full
                  // strength so every card is as readable as the centred one.
                  final d = (i - page).abs().clamp(0.0, 2.0);
                  final k = 1 - (d * .05).clamp(0.0, .10);
                  return Transform.scale(
                    scale: k,
                    child: Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 16 : 4, right: 4),
                      child: _RecCard(app: c.apps[i], from: c.id),
                    ),
                  );
                },
              ),
            ),
          );
        }),
      ]),
    );
  }
}

class _RecCard extends StatelessWidget {
  final OrionApp app;
  final String from;
  const _RecCard({required this.app, required this.from});

  @override
  Widget build(BuildContext context) {
    return OrionTint(
      url: app.icon,
      builder: (context, bg0, fg0) {
        final bg = bg0 ?? Pal.field;
        final fg = fg0 ?? Pal.ink;
        return SpringTap(
          radius: BorderRadius.circular(28),
          onTap: () => openOrionApp(context, app, from),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 420),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
            child: Stack(children: [
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Container(
                    width: 132,
                    height: 132,
                    decoration: ShapeDecoration(
                        color: fg.withOpacity(.1), shape: orionBlob(9, inner: .88)),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 44),
                  child: OrionIcon(app: app, size: 84, state: true),
                ),
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // text colour eases with the background (same 420 ms),
                        // so contrast never flashes wrong while the tint loads
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOut,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg, fontSize: 16, fontWeight: FontWeight.w800),
                          child: Text(app.name),
                        ),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOut,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: fg.withOpacity(.8), fontSize: 12),
                          child: Text(app.category),
                        ),
                      ],
                    ),
                  ),
              ),
            ]),
          ),
        );
      },
    );
  }
}

// ───────────────────────── spotlight (numbered) ──────────────────────────

class OrionSpotlight extends StatelessWidget {
  final OrionCollection collection;
  const OrionSpotlight({super.key, required this.collection});

  @override
  Widget build(BuildContext context) {
    final c = collection;
    final apps = c.apps.take(6).toList();
    final cols = <List<int>>[];
    for (var i = 0; i < apps.length; i += 3) {
      cols.add([for (var k = i; k < math.min(i + 3, apps.length); k++) k]);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle(c.title, subtitle: c.subtitle),
        SizedBox(
          height: 228,
          child: ListView(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(500),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final col in cols)
                SizedBox(
                  width: 312,
                  child: Column(children: [
                    for (final i in col)
                      SizedBox(
                        height: 76,
                        child: SpringTap(
                          onTap: () => openOrionApp(context, apps[i], c.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            child: Row(children: [
                              SizedBox(
                                width: 30,
                                child: Text('${i + 1}',
                                    style: TextStyle(
                                        color: Pal.accent,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800)),
                              ),
                              OrionIcon(
                                  app: apps[i],
                                  size: 56,
                                  state: true,
                                  heroTag: _heroTag(c.id, apps[i].id)),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(apps[i].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: Pal.ink,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                        [apps[i].category, apps[i].size]
                                            .where((e) => e.isNotEmpty && e != 'Varies')
                                            .join(' · '),
                                        maxLines: 1,
                                        style: TextStyle(color: Pal.sub, fontSize: 12.5)),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── ranked chart (stars) ──────────────────────────

class OrionRanked extends StatelessWidget {
  final OrionCollection collection;
  const OrionRanked({super.key, required this.collection});

  static const _pts = [9, 7, 6, 8, 4, 5];

  @override
  Widget build(BuildContext context) {
    final c = collection;
    final cols = <List<int>>[];
    for (var i = 0; i < c.apps.length; i += 3) {
      cols.add([for (var k = i; k < math.min(i + 3, c.apps.length); k++) k]);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle(c.title, subtitle: c.subtitle),
        SizedBox(
          height: 3 * 68.0,
          child: ListView(
            scrollDirection: Axis.horizontal,
            cacheExtent: PerfSettings.listExtent(500),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final col in cols)
                SizedBox(
                  width: 296,
                  child: Column(children: [
                    for (final rank in col)
                      SizedBox(
                        height: 68,
                        child: SpringTap(
                          onTap: () => openOrionApp(context, c.apps[rank], c.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            child: Row(children: [
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: ShapeDecoration(
                                  color: rank < 3 ? Pal.tint : Pal.field,
                                  shape: orionBlob(_pts[rank % _pts.length], inner: .88),
                                ),
                                child: Text('${rank + 1}',
                                    style: TextStyle(
                                        color: Pal.ink,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(width: 12),
                              OrionIcon(
                                  app: c.apps[rank],
                                  size: 52,
                                  heroTag: _heroTag(c.id, c.apps[rank].id)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.apps[rank].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: Pal.ink,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700)),
                                    Row(children: [
                                      Icon(Icons.star_rounded, size: 14, color: Pal.gold),
                                      const SizedBox(width: 4),
                                      Text(compactCount(c.apps[rank].stars ?? 0),
                                          style: TextStyle(color: Pal.sub, fontSize: 12)),
                                      Flexible(
                                        child: Text(' · ${c.apps[rank].category}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: Pal.sub, fontSize: 12)),
                                      ),
                                    ]),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── categories (blobs) ────────────────────────────

class OrionCategories extends StatelessWidget {
  final OrionCollection collection;
  final void Function(String label) onPick;
  const OrionCategories({super.key, required this.collection, required this.onPick});

  static const _pts = [9, 8, 4, 6, 5, 8, 6];
  static const _inner = [.86, .8, .7, .88, .82, .78, .84];

  @override
  Widget build(BuildContext context) {
    final c = collection;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (c.title.isNotEmpty) OrionSectionTitle(c.title, subtitle: c.subtitle),
        SizedBox(
          height: 128,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: c.categoryCards.length,
            itemBuilder: (_, i) {
              final card = c.categoryCards[i];
              return _CategoryBlob(
                card: card,
                points: _pts[i % _pts.length],
                inner: _inner[i % _inner.length],
                onTap: () => onPick(card.label),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _CategoryBlob extends StatefulWidget {
  final OrionCategoryCard card;
  final int points;
  final double inner;
  final VoidCallback onTap;
  const _CategoryBlob(
      {required this.card, required this.points, required this.inner, required this.onTap});

  @override
  State<_CategoryBlob> createState() => _CategoryBlobState();
}

class _CategoryBlobState extends State<_CategoryBlob> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final accent = orionHex(widget.card.accent, Pal.accent);
    final (bg, fg) = orionTonal(accent);
    return SizedBox(
      width: 88,
      child: SpringTap(
        radius: BorderRadius.circular(24),
        onTap: widget.onTap,
        child: Listener(
          onPointerDown: (_) => setState(() => _down = true),
          onPointerUp: (_) => setState(() => _down = false),
          onPointerCancel: (_) => setState(() => _down = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(children: [
              // the blob rounds out and turns while pressed
              AnimatedRotation(
                turns: _down ? 30 / 360 : 0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: bg,
                    shape: orionBlob(widget.points,
                        inner: _down ? .97 : widget.inner, round: .55),
                  ),
                  child: AnimatedRotation(
                    turns: _down ? -30 / 360 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: Icon(orionIconFor(widget.card.icon), size: 30, color: fg),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(widget.card.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Pal.ink, fontSize: 13, fontWeight: FontWeight.w700)),
              Text('${widget.card.count} apps',
                  style: TextStyle(color: Pal.sub, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── bundles (folders) ─────────────────────────────

class OrionBundles extends StatelessWidget {
  final OrionCollection collection;
  const OrionBundles({super.key, required this.collection});

  static const _fan = [-6.0, 5.0, 3.0, -4.0];

  @override
  Widget build(BuildContext context) {
    final c = collection;
    final cycle = [0.0, 40.0, -40.0];
    final base = HSLColor.fromColor(Pal.accent);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle(c.title, subtitle: c.subtitle),
        SizedBox(
          height: 236,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: c.bundles.length,
            itemBuilder: (_, i) {
              final b = c.bundles[i];
              final seed = b.color != null
                  ? orionHex(b.color, Pal.accent)
                  : base.withHue((base.hue + cycle[i % 3]) % 360).toColor();
              final (bg, _) = orionTonal(seed);
              return SizedBox(
                width: 164,
                child: SpringTap(
                  radius: BorderRadius.circular(28),
                  onTap: () => _openBundle(context, b),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 156,
                        height: 156,
                        decoration: BoxDecoration(
                            color: bg, borderRadius: BorderRadius.circular(40)),
                        child: Stack(children: [
                          Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              for (var r = 0; r < 2; r++)
                                Padding(
                                  padding: EdgeInsets.only(top: r == 0 ? 0 : 10),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    for (var k = 0; k < 2; k++)
                                      if (r * 2 + k < b.apps.length)
                                        Padding(
                                          padding: EdgeInsets.only(left: k == 0 ? 0 : 10),
                                          child: Transform.rotate(
                                            angle: _fan[(r * 2 + k) % 4] * math.pi / 180,
                                            child: OrionIcon(
                                                app: b.apps[r * 2 + k], size: 54),
                                          ),
                                        ),
                                  ]),
                                ),
                            ]),
                          ),
                          if (b.badge != null)
                            Positioned(
                              top: 12,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                    color: Pal.accent,
                                    borderRadius: BorderRadius.circular(10)),
                                child: Text(b.badge!,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800)),
                              ),
                            ),
                        ]),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: SizedBox(
                          height: 38,
                          child: Text(b.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Pal.ink,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text('${b.apps.length} apps',
                            style: TextStyle(color: Pal.sub, fontSize: 12)),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  void _openBundle(BuildContext context, OrionBundle b) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Pal.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        maxChildSize: .92,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
          children: [
            Center(
              child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                      color: Pal.line, borderRadius: BorderRadius.circular(4))),
            ),
            OrionSectionTitle(b.title, subtitle: b.description),
            for (var i = 0; i < b.apps.length; i++)
              OrionAppRow(
                  app: b.apps[i],
                  index: i,
                  count: b.apps.length,
                  from: 'bundle-${b.id}',
                  onBeforeOpen: () => Navigator.of(sheet).pop()),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── update strip ──────────────────────────────────

class OrionUpdateDeck extends StatelessWidget {
  final List<OrionApp> apps;
  final VoidCallback onTap;
  const OrionUpdateDeck({super.key, required this.apps, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final n = apps.length;
    final shown = apps.take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: SpringTap(
        radius: BorderRadius.circular(28),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: Pal.surface, borderRadius: BorderRadius.circular(28)),
          child: Row(children: [
            SizedBox(
              width: 40.0 + (shown.length - 1) * 22,
              height: 40,
              child: Stack(children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                      left: i * 22.0,
                      child: OrionIcon(app: shown[i], size: 40)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n == 1 ? '1 update ready' : '$n updates ready',
                    style: TextStyle(
                        color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                Text(
                    apps.take(2).map((a) => a.name).join(', ') +
                        (n > 2 ? ' +${n - 2}' : ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Pal.sub, fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: Pal.sub),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── list row ──────────────────────────────────────

class OrionAppRow extends ConsumerWidget {
  final OrionApp app;
  final int index;
  final int count;
  final String from;
  final VoidCallback? onBeforeOpen;

  /// Shows an Update / Install button, so an update is one tap from a list
  /// instead of list -> details -> button.
  final bool action;
  const OrionAppRow({
    super.key,
    required this.app,
    this.index = 0,
    this.count = 1,
    this.from = 'list',
    this.onBeforeOpen,
    this.action = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = orionStatusText(ref, app);
    final r = BorderRadius.vertical(
      top: Radius.circular(index == 0 ? 20 : 4),
      bottom: Radius.circular(index == count - 1 ? 20 : 4),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 1, 16, 1),
      child: Container(
        decoration: BoxDecoration(color: Pal.surface, borderRadius: r),
        child: SpringTap(
          radius: r,
          onTap: () {
            onBeforeOpen?.call();
            openOrionApp(context, app, from);
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              OrionIcon(
                  app: app,
                  size: 52,
                  state: true,
                  heroTag: _heroTag(from, app.id)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.layers_outlined, size: 13, color: Pal.accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(app.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Pal.sub, fontSize: 11.5)),
                    ),
                  ]),
                  Text(app.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Pal.ink, fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(
                      status?.$1 ??
                          [app.author, app.size]
                              .where((e) => e.isNotEmpty && e != 'Varies')
                              .join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: status?.$2 ?? Pal.sub,
                          fontSize: 12.5,
                          fontWeight: status != null ? FontWeight.w600 : FontWeight.w400)),
                ]),
              ),
              if (action) _RowAction(app: app),
              if (!action && (app.stars ?? 0) > 0) ...[
                Icon(Icons.star_rounded, size: 14, color: Pal.gold),
                const SizedBox(width: 2),
                Text(compactCount(app.stars!),
                    style: TextStyle(color: Pal.sub, fontSize: 12)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Update / Install pill for list rows (see [OrionAppRow.action]).
class _RowAction extends ConsumerWidget {
  final OrionApp app;
  const _RowAction({required this.app});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (st, _) = orionCardState(ref, app);
    final label = switch (st) {
      OrionCardState.update => 'Update',
      OrionCardState.ready => 'Install',
      OrionCardState.none => 'Get',
      _ => null,
    };
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: FilledButton.tonal(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        onPressed: () => st == OrionCardState.ready
            ? orionInstall(context, ref, app)
            : orionDownload(context, ref, app),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}
