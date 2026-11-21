import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/utils/image_cache.dart';
import '../../../../core/utils/image_url.dart';
import '../../../../core/state/perf_settings.dart';
import '../../../../widgets/smart_image.dart';
import '../../../../data/orion/orion_logic.dart';
import '../../../../data/orion/orion_models.dart';
import '../../../../theme/palette.dart';
import '../../state/orion_state.dart';

// ───────────────────────── press + entrance motion ───────────────────────

/// Squash-on-press with a spring-back overshoot, ripple and a selection tick
/// (Orion's `springClick`).
class SpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius radius;
  const SpringTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.radius = const BorderRadius.all(Radius.circular(20)),
  });

  @override
  State<SpringTap> createState() => _SpringTapState();
}

class _SpringTapState extends State<SpringTap> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _down ? 0.94 : 1,
      duration: Duration(milliseconds: _down ? 90 : 340),
      curve: _down ? Curves.easeOut : Curves.easeOutBack,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: widget.radius,
          onHighlightChanged: (v) => setState(() => _down = v),
          onTap: widget.onTap == null
              ? null
              : () {
                  PerfSettings.tick();
                  widget.onTap!();
                },
          onLongPress: widget.onLongPress,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Rise-and-fade entrance. It plays every time a new [id] appears, so a
/// category switch (or a new search) re-animates its results instead of only
/// the first load. Items past the first screenful appear as-is, so flinging
/// never shows rows sliding in. The widget key follows [id], which is what
/// makes Flutter build a fresh state (and a fresh animation) for a new id.
class Reveal extends StatefulWidget {
  final String id;
  final int index;
  final Widget child;
  Reveal({required this.id, required this.child, this.index = 0})
      : super(key: ValueKey('reveal|$id'));

  static final Set<String> _done = {};

  /// Forget what already played (pull-to-refresh replays the page).
  static void reset() => _done.clear();

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _a =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  late final Animation<Offset> _slide =
      Tween<Offset>(begin: const Offset(0, .06), end: Offset.zero).animate(_a);
  late final Animation<double> _scale =
      Tween<double>(begin: .97, end: 1).animate(_a);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (Reveal._done.length > 800) Reveal._done.clear();
    if (PerfSettings.noAnim.value ||
        widget.index > 8 ||
        Reveal._done.contains(widget.id)) {
      _c.value = 1;
    } else {
      _t = Timer(Duration(milliseconds: widget.index.clamp(0, 9) * 40), () {
        if (!mounted) return;
        _c.forward().whenComplete(() => Reveal._done.add(widget.id));
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fade/Slide/Scale transitions animate on the compositor: the child is
    // not repainted every frame (the old Opacity + Transform was).
    return RepaintBoundary(
      child: FadeTransition(
        opacity: _a,
        child: SlideTransition(
          position: _slide,
          child: ScaleTransition(scale: _scale, child: widget.child),
        ),
      ),
    );
  }
}

/// Grey shimmer block used by the loading skeleton.
class OrionSkeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const OrionSkeleton({super.key, this.width, required this.height, this.radius = 16});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Pal.field,
      highlightColor: Pal.soft,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Pal.field,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

// ───────────────────────── images ────────────────────────────────────────

/// Remote image drawn as the image itself. Orion's chain: small WebP through
/// the proxy, then the raw URL, then a hued monogram. A skeleton fills the
/// box while loading, so nothing blinks in.
class OrionImage extends StatefulWidget {
  final String url;
  final String name;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;

  /// Pixel width requested from the proxy (icons: 256).
  final int px;
  const OrionImage({
    super.key,
    required this.url,
    required this.name,
    this.width,
    this.height,
    this.radius = 12,
    this.fit = BoxFit.cover,
    this.px = 256,
  });

  @override
  State<OrionImage> createState() => _OrionImageState();
}

class _OrionImageState extends State<OrionImage> {
  @override
  Widget build(BuildContext context) {
    // One shared image pipeline (cache, proxy fallback, monogram) for the
    // whole app: see SmartImage / ImageHub.
    return SmartImage(
      widget.url,
      name: widget.name.isEmpty ? '?' : widget.name,
      width: widget.width,
      height: widget.height,
      radius: widget.radius,
      fit: widget.fit,
      px: widget.px,
    );
  }
}

// ───────────────────────── icon-derived colour ───────────────────────────

final Map<String, Color?> _tints = {};

/// Signature colour of an app icon: the dominant saturated hue, averaged
/// inside its 30° bucket (port of Orion's `dominant`). Null for monochrome.
Future<Color?> orionIconColor(String url) async {
  if (url.isEmpty) return null;
  if (_tints.containsKey(url)) return _tints[url];
  if (_tints.length > 2000) _tints.clear();
  try {
    final file = await ImageHub.fetch(url, px: 96);
    if (file == null) return _tints[url] = null;
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(),
        targetWidth: 24, targetHeight: 24);
    final img = (await codec.getNextFrame()).image;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return _tints[url] = null;
    final w = List<double>.filled(12, 0);
    final rgb = List.generate(12, (_) => List<double>.filled(3, 0));
    for (var i = 0; i < 24 * 24; i++) {
      final r = data.getUint8(i * 4),
          g = data.getUint8(i * 4 + 1),
          b = data.getUint8(i * 4 + 2),
          a = data.getUint8(i * 4 + 3);
      if (a < 160) continue;
      final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
      final k = hsv.saturation * hsv.value;
      if (k < .18) continue;
      final bucket = (hsv.hue / 30).floor().clamp(0, 11);
      w[bucket] += k;
      rgb[bucket][0] += r * k;
      rgb[bucket][1] += g * k;
      rgb[bucket][2] += b * k;
    }
    var best = 0;
    for (var i = 1; i < 12; i++) {
      if (w[i] > w[best]) best = i;
    }
    if (w[best] < 4) return _tints[url] = null;
    return _tints[url] = Color.fromARGB(
        255,
        (rgb[best][0] / w[best]).round(),
        (rgb[best][1] / w[best]).round(),
        (rgb[best][2] / w[best]).round());
  } catch (_) {
    return _tints[url] = null;
  }
}

/// (container, onContainer) pair derived from [c], like Material's tonal roles.
(Color, Color) orionTonal(Color c) {
  final h = HSLColor.fromColor(c).hue;
  final dark = Pal.dark;
  return (
    HSLColor.fromAHSL(1, h, .55, dark ? .26 : .88).toColor(),
    HSLColor.fromAHSL(1, h, .6, dark ? .86 : .22).toColor(),
  );
}

/// Builds with the icon's tonal colours once they are known.
class OrionTint extends StatefulWidget {
  final String url;
  final Widget Function(BuildContext, Color? bg, Color? fg) builder;
  const OrionTint({super.key, required this.url, required this.builder});

  @override
  State<OrionTint> createState() => _OrionTintState();
}

class _OrionTintState extends State<OrionTint> {
  Color? _c;

  @override
  void initState() {
    super.initState();
    _c = _tints[widget.url];
    if (!_tints.containsKey(widget.url)) {
      orionIconColor(widget.url).then((v) {
        if (mounted) setState(() => _c = v);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _c == null ? null : orionTonal(_c!);
    return widget.builder(context, t?.$1, t?.$2);
  }
}

// ───────────────────────── app icon with install state ───────────────────

/// App icon. With [state], download progress wraps it as a ring and the
/// install state sits in a cut-out corner badge (Orion's `AppIcon`).
class OrionIcon extends ConsumerWidget {
  final OrionApp app;
  final double size;
  final bool state;

  /// Hero tag for the icon hand-off to the details page (null = none).
  final String? heroTag;
  const OrionIcon({
    super.key,
    required this.app,
    required this.size,
    this.state = false,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget icon(double s, double radius) => OrionImage(
        url: app.icon, name: app.name, width: s, height: s, radius: radius);
    Widget wrap(Widget w) => heroTag == null
        ? w
        : Hero(
            tag: heroTag!,
            flightShuttleBuilder: (_, anim, __, ___, ____) => icon(size, size * .24),
            child: w);

    if (!state) return wrap(icon(size, size * .24));

    final (st, p) = orionCardState(ref, app);
    final cs = Theme.of(context).colorScheme;
    final down = st == OrionCardState.downloading;
    final inset = down ? size * .2 : 0.0;
    final inner = size - inset * 2;
    final badge = switch (st) {
      OrionCardState.ready => (Icons.install_mobile, cs.primary, cs.onPrimary),
      OrionCardState.update => (Icons.arrow_upward, cs.tertiaryContainer, cs.onTertiaryContainer),
      OrionCardState.installed => (Icons.check, cs.secondaryContainer, cs.onSecondaryContainer),
      _ => null,
    };
    final bs = (size * .36).clamp(16.0, 28.0);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Center(
          child: wrap(AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            width: inner,
            height: inner,
            child: OrionImage(
                url: app.icon,
                name: app.name,
                width: inner,
                height: inner,
                radius: down ? inner / 2 : size * .24),
          )),
        ),
        if (down)
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: p),
              duration: const Duration(milliseconds: 300),
              builder: (_, v, __) => CircularProgressIndicator(
                value: p <= 0 ? null : v,
                strokeWidth: 3,
                strokeCap: StrokeCap.round,
                color: cs.primary,
                backgroundColor: cs.primary.withOpacity(.15),
              ),
            ),
          ),
        if (badge != null)
          Positioned(
            right: -size * .08,
            bottom: -size * .08,
            child: AnimatedScale(
              scale: 1,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              child: Container(
                width: bs,
                height: bs,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: Pal.surface, shape: BoxShape.circle),
                child: Container(
                  decoration: BoxDecoration(color: badge.$2, shape: BoxShape.circle),
                  child: Icon(badge.$1, size: bs * .56, color: badge.$3),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// "Installed · v1.2" / "Update · v1.3" / "Downloading 40%" for list rows.
(String, Color)? orionStatusText(WidgetRef ref, OrionApp app) {
  final (st, p) = orionCardState(ref, app);
  final cs = Pal.accent;
  final installed = ref.watch(orionInstalledProvider.select((a) => a.valueOrNull?[app.id]));
  switch (st) {
    case OrionCardState.downloading:
      return (p > 0 ? 'Downloading ${(p * 100).round()}%' : 'Starting download', cs);
    case OrionCardState.ready:
      return ('Ready to install', cs);
    case OrionCardState.update:
      return ('Update · v${preferredVersion(app).replaceFirst(RegExp(r'^[vV]'), '')}', cs);
    case OrionCardState.installed:
      return ('Installed · v${(installed ?? '').replaceFirst(RegExp(r'^[vV]'), '')}', Pal.sub);
    case OrionCardState.none:
      return null;
  }
}

/// 12.3k style count for stars.
String compactCount(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}k';
  return '${(n / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
}

/// Font Awesome names used by Orion's config, mapped to Material icons.
IconData orionIconFor(String? fa, [IconData fallback = Icons.layers_outlined]) {
  const m = <String, IconData>{
    'fa-headphones': Icons.headphones,
    'fa-film': Icons.movie_outlined,
    'fa-dragon': Icons.auto_awesome,
    'fa-heart-pulse': Icons.monitor_heart_outlined,
    'fa-user-shield': Icons.shield_outlined,
    'fa-comments': Icons.forum_outlined,
    'fa-code': Icons.code,
    'fa-book-open': Icons.menu_book_outlined,
    'fa-briefcase': Icons.work_outline,
    'fa-toolbox': Icons.handyman_outlined,
    'fa-photo-film': Icons.perm_media_outlined,
    'fa-layer-group': Icons.layers_outlined,
    'fa-bolt': Icons.bolt,
    'fa-terminal': Icons.terminal,
    'fa-wand-magic-sparkles': Icons.auto_fix_high,
    'fa-rocket': Icons.rocket_launch_outlined,
  };
  return m[fa] ?? fallback;
}

Color orionHex(String? s, Color fb) {
  final t = (s ?? '').trim().replaceFirst('#', '');
  if (t.length != 6) return fb;
  final v = int.tryParse(t, radix: 16);
  return v == null ? fb : Color(0xFF000000 | v);
}

/// Scalloped "cookie" blob (Orion's Material shapes) as a ShapeBorder.
ShapeBorder orionBlob(int points, {double inner = .86, double round = .55}) =>
    StarBorder(
      points: points.toDouble(),
      innerRadiusRatio: inner,
      pointRounding: round,
      valleyRounding: round,
    );

double orionLerp(double a, double b, double t) => a + (b - a) * t.clamp(0.0, 1.0);
double orionAbs(double v) => math.min(v.abs(), 1);
