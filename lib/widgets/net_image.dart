import 'package:flutter/material.dart';
import 'smart_image.dart';

/// Network image (screenshots, banners, avatars). Same API as before; the
/// loading, fallback chain, cache and retry now live in [SmartImage] so every
/// picture in the app behaves the same way.
class NetImage extends StatelessWidget {
  final String url;
  final double? width, height;
  final BoxFit fit;
  final double radius;
  final int? memCacheHeight;
  const NetImage(this.url,
      {super.key,
      this.width,
      this.height,
      this.fit = BoxFit.cover,
      this.radius = 0,
      this.memCacheHeight});

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    int? px;
    if (width == null && memCacheHeight != null) px = memCacheHeight;
    final w = width;
    if (px == null && (w == null || !w.isFinite)) {
      final h = height;
      if (h != null && h.isFinite) px = (h * dpr).round();
    }
    return SmartImage(url,
        width: width,
        height: height,
        fit: fit,
        radius: radius,
        px: px,
        showRetry: true);
  }
}
