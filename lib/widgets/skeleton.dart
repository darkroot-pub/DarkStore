import 'package:flutter/material.dart';

import '../core/state/perf_settings.dart';
import '../theme/palette.dart';

/// ONE shared shimmer clock for everything inside it. Every [Skeleton] block
/// paints from this single animation (no widget rebuilds, no animation per
/// block), so a whole page of placeholders costs about one controller.
/// With Lite mode or "Disable animations" the blocks stay still.
class SkeletonScope extends StatefulWidget {
  final Widget child;
  const SkeletonScope({super.key, required this.child});

  @override
  State<SkeletonScope> createState() => _SkeletonScopeState();
}

class _SkeletonScopeState extends State<SkeletonScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    if (!PerfSettings.calm) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SkeletonClock(notifier: _c, child: widget.child);
}

class _SkeletonClock extends InheritedNotifier<AnimationController> {
  const _SkeletonClock({required AnimationController super.notifier, required super.child});
}

/// A quiet placeholder block with a soft light sweep.
class Skeleton extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const Skeleton({super.key, this.width, required this.height, this.radius = 12});

  /// Round placeholder (avatars, category bubbles).
  const Skeleton.circle(double size, {Key? key})
      : this(key: key, width: size, height: size, radius: 999);

  @override
  Widget build(BuildContext context) {
    final clock = context
        .dependOnInheritedWidgetOfExactType<_SkeletonClock>()
        ?.notifier;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _SkeletonPainter(
          clock,
          Pal.field,
          Colors.white.withOpacity(Pal.dark ? .07 : .55),
          radius,
        ),
      ),
    );
  }
}

class _SkeletonPainter extends CustomPainter {
  final Animation<double>? t;
  final Color base;
  final Color light;
  final double radius;
  _SkeletonPainter(this.t, this.base, this.light, this.radius) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rr = RRect.fromRectAndRadius(
        Offset.zero & size, Radius.circular(radius.clamp(0.0, size.shortestSide / 2).toDouble()));
    canvas.drawRRect(rr, Paint()..color = base);
    final v = t?.value;
    if (v == null) return; // still (calm mode / no scope)
    final w = size.width;
    final dx = (v * 2.2 - .6) * w;
    final shader = LinearGradient(
      colors: [light.withOpacity(0), light, light.withOpacity(0)],
      stops: const [0, .5, 1],
    ).createShader(Rect.fromLTWH(dx - w * .3, 0, w * .6, size.height));
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SkeletonPainter old) =>
      old.base != base || old.light != light || old.radius != radius || old.t != t;
}
