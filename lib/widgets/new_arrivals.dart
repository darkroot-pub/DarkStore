import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/state/perf_settings.dart';
import '../data/models/app_model.dart';
import '../features/orion/presentation/widgets/orion_motion.dart'
    show OrionTint, SpringTap, orionBlob;
import '../features/orion/presentation/widgets/orion_sections.dart'
    show OrionSectionTitle;
import '../theme/palette.dart';
import 'app_icon.dart';
import 'category_shelves.dart' show ShelfData, showShelfSheet;
import 'smart_image.dart';

/// "Added 3 days ago" for [ms] (empty when the date is unknown).
String addedAgo(int ms) {
  if (ms <= 0) return '';
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inHours < 24) return 'Added today';
  if (d.inDays == 1) return 'Added yesterday';
  if (d.inDays < 14) return 'Added ${d.inDays} days ago';
  if (d.inDays < 60) return 'Added ${(d.inDays / 7).floor()} weeks ago';
  return 'Added ${(d.inDays / 30).floor()} months ago';
}

/// DarkStore's newest apps (newest first): big cards that glide with a little
/// parallax, each in the colour of its own icon, with a pulsing NEW tag, a peek
/// of its first screenshot and when it was added. The arrow opens the full list.
class NewArrivals extends StatefulWidget {
  /// Cards shown (newest first, at most ~10).
  final List<AppModel> apps;

  /// Everything that is new, for the "see all" list.
  final List<AppModel> all;
  const NewArrivals({super.key, required this.apps, required this.all});

  @override
  State<NewArrivals> createState() => _NewArrivalsState();
}

class _NewArrivalsState extends State<NewArrivals> {
  late final PageController _pc = PageController(viewportFraction: .86);

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apps = widget.apps;
    if (apps.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OrionSectionTitle('New on DarkStore',
            subtitle: 'Just added, newest first',
            onMore: () => showShelfSheet(
                context,
                ShelfData('new-arrivals', 'New on DarkStore', const [], widget.all,
                    subtitle: 'Newest first'))),
        SizedBox(
          height: 186,
          child: PageView.builder(
            controller: _pc,
            padEnds: false,
            itemCount: apps.length,
            itemBuilder: (context, i) => AnimatedBuilder(
              animation: _pc,
              builder: (context, _) {
                final page = _pc.hasClients && _pc.position.haveDimensions
                    ? (_pc.page ?? 0.0)
                    : 0.0;
                final off = (i - page).clamp(-1.0, 1.0);
                return Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 16 : 6, right: 6),
                  child: RepaintBoundary(child: _Card(app: apps[i], offset: off, rank: i)),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  final AppModel app;
  final double offset;
  final int rank;
  const _Card({required this.app, required this.offset, required this.rank});

  @override
  Widget build(BuildContext context) {
    final shot = app.screenshots.isNotEmpty ? app.screenshots.first : '';
    final when = addedAgo(app.addedAt);
    return OrionTint(
      url: app.logo,
      builder: (context, bg0, fg0) {
        final bg = bg0 ?? Pal.tint;
        final fg = fg0 ?? Pal.ink;
        return Transform.scale(
          scale: 1 - offset.abs() * .06,
          child: SpringTap(
            radius: BorderRadius.circular(26),
            onTap: () => context.push('/app/${app.id}'),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOut,
              clipBehavior: Clip.antiAlias,
              decoration:
                  BoxDecoration(color: bg, borderRadius: BorderRadius.circular(26)),
              child: Stack(children: [
                Positioned(
                  right: -40,
                  bottom: -56,
                  child: Transform.translate(
                    offset: Offset(offset * 70, 0),
                    child: Container(
                      width: 170,
                      height: 170,
                      decoration: ShapeDecoration(
                          color: fg.withOpacity(.08), shape: orionBlob(10, inner: .88)),
                    ),
                  ),
                ),
                if (shot.isNotEmpty)
                  Positioned(
                    right: 18,
                    bottom: -30,
                    child: Transform.translate(
                      offset: Offset(offset * 46, 0),
                      child: Transform.rotate(
                        angle: 6 * math.pi / 180,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 6,
                                  offset: Offset(0, 3))
                            ],
                          ),
                          child: SmartImage(shot,
                              width: 86, height: 168, radius: 14, px: 400),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FractionallySizedBox(
                    widthFactor: shot.isEmpty ? 1 : .64,
                    alignment: Alignment.centerLeft,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        AppIcon(url: app.logo, size: 52, radius: 14, name: app.name),
                        const SizedBox(width: 10),
                        if (rank < 3) _NewTag(color: fg),
                      ]),
                      const Spacer(),
                      Text(app.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: fg, fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(
                          [app.category, app.sizeLabel]
                              .where((e) => e.isNotEmpty)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: fg.withOpacity(.75), fontSize: 12.5)),
                      if (when.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                              color: fg.withOpacity(.12),
                              borderRadius: BorderRadius.circular(10)),
                          child: Text(when,
                              style: TextStyle(
                                  color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ]),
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

/// A small "NEW" tag that breathes (still in Lite / no-animations).
class _NewTag extends StatefulWidget {
  final Color color;
  const _NewTag({required this.color});
  @override
  State<_NewTag> createState() => _NewTagState();
}

class _NewTagState extends State<_NewTag> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    if (!PerfSettings.calm) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.scale(
        scale: 1 + .07 * Curves.easeInOut.transform(_c.value),
        child: child,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: const LinearGradient(colors: [Color(0xFFFF6B6B), Color(0xFFFF9F43)]),
        ),
        child: const Text('NEW',
            style: TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                letterSpacing: .8)),
      ),
    );
  }
}
