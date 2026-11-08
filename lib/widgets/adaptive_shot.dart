import 'dart:io';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/material.dart';
import 'net_image.dart';
import '../core/utils/image_cache.dart';

/// A screenshot that keeps its own shape: portrait phones stay tall, landscape
/// games/tablet shots become wide. The real width/height is read once from the
/// shared image cache (same file the picture itself uses, so nothing is
/// downloaded twice) and the box then sizes itself to fit [height] (shrinking
/// when a landscape picture would be wider than the screen).
class AdaptiveShot extends StatefulWidget {
  final String url;
  final double height;
  final double radius;
  final double minWidth;
  const AdaptiveShot(this.url,
      {super.key, this.height = 220, this.radius = 12, this.minWidth = 70});
  @override
  State<AdaptiveShot> createState() => _AdaptiveShotState();
}

class _AdaptiveShotState extends State<AdaptiveShot> {
  static final Map<String, double> _aspects = {};
  double? _aspect;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant AdaptiveShot old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _aspect = null;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final known = _aspects[widget.url];
    if (known != null) {
      _aspect = known;
      return;
    }
    final gen = ++_gen;
    double a = .56;
    try {
      final File? f = await ImageHub.fetch(widget.url, px: 512);
      if (f != null) {
        final codec = await instantiateImageCodec(await f.readAsBytes(), targetWidth: 32);
        final fr = await codec.getNextFrame();
        if (fr.image.height > 0) a = fr.image.width / fr.image.height;
        fr.image.dispose();
        codec.dispose();
      }
    } catch (_) {}
    _aspects[widget.url] = a;
    if (mounted && gen == _gen) setState(() => _aspect = a);
  }

  @override
  Widget build(BuildContext context) {
    final a = (_aspect ?? .56).clamp(.4, 2.4).toDouble();
    final maxW = MediaQuery.of(context).size.width * .86;
    var h = widget.height;
    var w = h * a;
    if (w > maxW) {
      w = maxW;
      h = w / a;
    }
    if (w < widget.minWidth) w = widget.minWidth;
    return NetImage(widget.url,
        width: w, height: h, radius: widget.radius, memCacheHeight: (h * 2).round());
  }
}

/// Orion's `prefetchShots`: when an app page opens, its screenshots after the
/// first two are pulled into the disk cache (two at a time), so the lane
/// paints them from disk as it is scrolled.
class PrefetchShots extends StatefulWidget {
  final List<String> urls;
  final Widget child;
  const PrefetchShots({super.key, required this.urls, required this.child});
  @override
  State<PrefetchShots> createState() => _PrefetchShotsState();
}

class _PrefetchShotsState extends State<PrefetchShots> {
  @override
  void initState() {
    super.initState();
    ImageHub.prefetchShots(widget.urls.skip(2));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
