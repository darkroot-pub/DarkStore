import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/state/perf_settings.dart';
import '../../boot/boot_gate.dart';
import '../../core/session/session_store.dart';

/// Opening sequence (~5.6 s) drawn with one controller and one painter:
///   0.0 s  stars drift in, a soft glow opens from the centre
///   0.3 s  three orbit rings draw themselves, 8 app tiles pop onto them
///   1.4 s  the tiles spiral inwards, faster and faster
///   2.7 s  they collapse into a shock-wave and the logo springs out
///   3.0 s  "DarkStore" slides in letter by letter, light sweeps the logo
///   3.9 s  tagline fades in, loading bar fills
///   5.4 s  fade out into the app
/// Tap (after 1.5 s) skips. With "remove animations" on it is a quick fade.
/// It does NOT navigate: it calls [onFinished] and the owner decides what next.
class IntroAnimation extends StatefulWidget {
  final VoidCallback onFinished;
  const IntroAnimation({super.key, required this.onFinished});
  @override
  State<IntroAnimation> createState() => _IntroAnimationState();
}

class _IntroAnimationState extends State<IntroAnimation>
    with SingleTickerProviderStateMixin {
  static const double _total = 5.6; // seconds
  late final AnimationController _c;
  bool _finished = false;
  bool _reduced = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: Duration(milliseconds: (_total * 1000).round()));
    _c.addStatusListener((st) {
      if (st == AnimationStatus.completed) _finish();
    });
    // the user's "Disable animations" choice (loaded from disk, a few ms)
    PerfSettings.load().then((_) {
      if (!mounted || !PerfSettings.noAnim.value) return;
      setState(() => _reduced = true);
      _c.animateTo(1, duration: const Duration(milliseconds: 700));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduced = MediaQuery.of(context).disableAnimations;
    if (_reduced) _c.duration = const Duration(milliseconds: 900);
    _c.forward();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  void _skip() {
    if (_c.value * _total < 1.5 || _finished) return;
    _c.value = 1; // completes the animation -> onFinished
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF070B18),
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          child: LayoutBuilder(builder: (context, box) {
            final size = Size(box.maxWidth, box.maxHeight);
            final cy = size.height * .42;
            return Stack(children: [
              // static deep-space gradient
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF070B18), Color(0xFF0E2347), Color(0xFF123A6B)],
                    ),
                  ),
                ),
              ),
              // rings, tiles, stars, shock-wave
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _IntroPainter(_c, _total, _reduced, cy),
                  ),
                ),
              ),
              // logo + title + tagline + bar
              AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final s = _c.value * _total;
                  return _Foreground(s: s, cy: cy, size: size, reduced: _reduced);
                },
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

double _clamp01(double v) => v.clamp(0.0, 1.0).toDouble();
double _p(double s, double start, double len) => _clamp01((s - start) / len);
double _easeOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _easeIn(double t) => t * t * t;
double _back(double t) {
  const c1 = 1.70158, c3 = c1 + 1;
  return 1 + c3 * math.pow(t - 1, 3).toDouble() + c1 * math.pow(t - 1, 2).toDouble();
}

class _Foreground extends StatelessWidget {
  final double s, cy;
  final Size size;
  final bool reduced;
  const _Foreground(
      {required this.s, required this.cy, required this.size, required this.reduced});

  @override
  Widget build(BuildContext context) {
    // reduced motion: jump straight to the logo / title part of the timeline
    final ls = reduced ? 2.6 + (s / 5.6) * 2.8 : s;
    final fadeOut = _p(ls, 5.35, .25);

    // logo
    final lp = reduced ? _p(s, 0, .5) : _p(ls, 2.6, .9);
    final logoScale = .25 + .75 * _back(lp);
    final pulse = 1 + .018 * math.sin(math.max(0, ls - 3.4) * 4);
    final sweep = _p(ls, 3.3, 1.0); // light sweep across the logo

    // title letters
    const title = 'DarkStore';
    final letters = <Widget>[];
    for (var i = 0; i < title.length; i++) {
      final p = _easeOut(_p(ls, 3.0 + i * .06, .5));
      letters.add(Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, (1 - p) * 20),
          child: Text(title[i],
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: i < 4 ? Colors.white : const Color(0xFF6CB6FF),
              )),
        ),
      ));
    }
    final tag = _easeOut(_p(ls, 3.9, .7));
    final bar = _p(ls, .5, 4.6);

    return Opacity(
      opacity: 1 - fadeOut,
      child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: cy - 62,
          child: Center(
            child: Opacity(
              opacity: _clamp01(lp * 1.6),
              child: Transform.scale(
                scale: logoScale * pulse,
                child: Container(
                  width: 124,
                  height: 124,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF3D8BFF)
                            .withOpacity(.35 + .25 * math.sin(math.max(0, ls - 3) * 3).abs()),
                        blurRadius: 40,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(fit: StackFit.expand, children: [
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Image.asset('assets/branding/logo.png',
                          fit: BoxFit.contain),
                    ),
                    // diagonal light sweep
                    if (sweep > 0 && sweep < 1)
                      Transform.translate(
                        offset: Offset(-160 + 320 * sweep, 0),
                        child: Transform.rotate(
                          angle: .5,
                          child: Container(
                            width: 36,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Colors.white.withOpacity(0),
                                Colors.white.withOpacity(.75),
                                Colors.white.withOpacity(0),
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: cy + 82,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: letters),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: cy + 132,
          child: Opacity(
            opacity: tag,
            child: Transform.translate(
              offset: Offset(0, (1 - tag) * 10),
              child: const Text('APPS  ·  GAMES  ·  OPEN SOURCE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Color(0xB3FFFFFF),
                      fontSize: 12,
                      letterSpacing: 2.4,
                      fontWeight: FontWeight.w600)),
            ),
          ),
        ),
        Positioned(
          left: size.width / 2 - 70,
          width: 140,
          top: size.height * .86,
          child: Opacity(
            opacity: _clamp01(_p(ls, .4, .5)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Container(
                height: 4,
                color: const Color(0x22FFFFFF),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: bar,
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          colors: [Color(0xFF3D8BFF), Color(0xFF6CE0FF)]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Star {
  final double x, y, speed, r, phase;
  const _Star(this.x, this.y, this.speed, this.r, this.phase);
}

class _IntroPainter extends CustomPainter {
  final Animation<double> anim;
  final double total;
  final bool reduced;
  final double cy;
  _IntroPainter(this.anim, this.total, this.reduced, this.cy)
      : super(repaint: anim);

  static final List<_Star> _stars = () {
    final r = math.Random(11);
    return List.generate(
        70,
        (_) => _Star(r.nextDouble(), r.nextDouble(), .01 + r.nextDouble() * .03,
            .6 + r.nextDouble() * 1.6, r.nextDouble() * 6.28));
  }();

  static const _tileColors = [
    Color(0xFF3D8BFF),
    Color(0xFF00B894),
    Color(0xFFFF7675),
    Color(0xFFFDCB6E),
    Color(0xFFA29BFE),
    Color(0xFF74B9FF),
    Color(0xFFFD79A8),
    Color(0xFF55EFC4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (reduced) return;
    final s = anim.value * total;
    final c = Offset(size.width / 2, cy);
    final base = math.min(size.width, size.height);
    final fade = 1 - _p(s, 5.35, .25);

    // stars
    final sp = Paint();
    for (final st in _stars) {
      final y = ((st.y - s * st.speed) % 1 + 1) % 1;
      final tw = .35 + .35 * math.sin(s * 2 + st.phase);
      sp.color = Colors.white.withOpacity(_clamp01(tw * _p(s, 0, .8) * fade));
      canvas.drawCircle(Offset(st.x * size.width, y * size.height), st.r, sp);
    }

    // glow
    final gp = _easeOut(_p(s, 0, 1.6));
    final pulse = 1 + .06 * math.sin(s * 3);
    final gr = base * .62 * gp * pulse;
    if (gr > 1) {
      canvas.drawCircle(
        c,
        gr,
        Paint()
          ..shader = RadialGradient(colors: [
            const Color(0xFF3D8BFF).withOpacity(.38 * fade),
            const Color(0xFF3D8BFF).withOpacity(0),
          ]).createShader(Rect.fromCircle(center: c, radius: gr)),
      );
    }

    final ringR = [base * .20, base * .33, base * .46];
    final conv = _easeIn(_p(s, 1.4, 1.4)); // 0..1 tiles fly inward

    // rings
    final rp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 3; k++) {
      final prog = _easeOut(_p(s, .3 + k * .25, 1.2));
      final a = prog * (1 - conv) * fade;
      if (a <= 0) continue;
      rp.color = Colors.white.withOpacity(.28 * a);
      final r = ringR[k] * (1 - conv * .5);
      canvas.drawArc(Rect.fromCircle(center: c, radius: r),
          s * .5 * (k.isEven ? 1 : -1), 2 * math.pi * prog, false, rp);
    }

    // tiles
    for (var i = 0; i < 8; i++) {
      final k = i % 3;
      final appear = _back(_p(s, .25 + i * .09, .6));
      if (appear <= 0) continue;
      final speed = (k.isEven ? 1 : -1) * (.55 + k * .12);
      final ang = i * 2 * math.pi / 8 + s * speed * (1 + conv * 3);
      final r = ringR[k] * (1 - conv);
      final pos = c + Offset(math.cos(ang), math.sin(ang)) * r;
      final alpha = _clamp01(1 - conv * conv) * fade;
      if (alpha <= 0) continue;
      final side = 38.0 * appear * (1 - conv * .55);
      final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: pos, width: side, height: side),
          Radius.circular(side * .28));
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(ang * .6);
      canvas.translate(-pos.dx, -pos.dy);
      final col = _tileColors[i];
      canvas.drawRRect(
          rect.shift(const Offset(0, 3)),
          Paint()
            ..color = Colors.black.withOpacity(.25 * alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawRRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [col.withOpacity(alpha), col.withOpacity(.65 * alpha)],
            ).createShader(rect.outerRect));
      // tiny white glyph so each tile reads as "an app"
      final g = Paint()..color = Colors.white.withOpacity(.9 * alpha);
      final u = side * .18;
      switch (i % 4) {
        case 0:
          canvas.drawCircle(pos, u * 1.1, g);
        case 1:
          canvas.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromCenter(center: pos, width: u * 2.2, height: u * 2.2),
                  Radius.circular(u * .5)),
              g);
        case 2:
          final p = Path()
            ..moveTo(pos.dx - u, pos.dy + u)
            ..lineTo(pos.dx, pos.dy - u * 1.2)
            ..lineTo(pos.dx + u, pos.dy + u)
            ..close();
          canvas.drawPath(p, g);
        default:
          for (var b = -1; b <= 1; b++) {
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromLTWH(pos.dx + b * u * .9 - u * .3,
                        pos.dy - u * (1 + b.abs() * .0) + (b == 0 ? 0 : u * .6),
                        u * .6, u * (b == 0 ? 2 : 1.4)),
                    Radius.circular(u * .3)),
                g);
          }
      }
      canvas.restore();
    }

    // shock-wave when the tiles meet
    final sw = _p(s, 2.7, 1.0);
    if (sw > 0 && sw < 1) {
      final r = base * .75 * _easeOut(sw);
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * (1 - sw) + .5
            ..color = const Color(0xFF9CD0FF).withOpacity(.7 * (1 - sw) * fade));
      final r2 = base * .5 * _easeOut(_p(s, 2.85, 1.0));
      if (r2 > 0) {
        canvas.drawCircle(
            c,
            r2,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.white.withOpacity(.35 * (1 - _p(s, 2.85, 1.0)) * fade));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IntroPainter old) => false; // repaints via [anim]
}

/// The router's '/splash'. After [BootGate] already played the animation it only
/// hands over (same colour as the animation, so nothing flashes). Reached any
/// other way, it plays the animation itself.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _went = false;

  @override
  void initState() {
    super.initState();
    if (BootGate.introPlayed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    }
  }

  Future<void> _afterIntro() async {
    if (SessionStore.snapshot == null) {
      await SessionStore.ready
          .timeout(const Duration(milliseconds: 2500), onTimeout: () {});
    }
    _go();
  }

  void _go() {
    if (!mounted || _went) return;
    _went = true;
    context.go(SessionStore.isLoggedIn ? '/apps' : '/login');
  }

  @override
  Widget build(BuildContext context) {
    if (BootGate.introPlayed) {
      return const ColoredBox(color: Color(0xFF070B18), child: SizedBox.expand());
    }
    return IntroAnimation(onFinished: _afterIntro);
  }
}
