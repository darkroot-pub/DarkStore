import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'smart_image.dart';
import '../core/utils/image_url.dart';
import '../theme/palette.dart';

/// Smart app icon: handles raster (png/jpg/webp) and SVG icons from any host
/// (Wikimedia SVG, GitHub raw, Play store images, etc.).
class AppIcon extends StatelessWidget {
  final String url;
  final double size;
  final double radius;

  /// Optional app name: lets a failed icon show a coloured monogram.
  final String name;

  const AppIcon({
    super.key,
    required this.url,
    this.size = 56,
    this.radius = 12,
    this.name = '',
  });

  static bool isSvgUrl(String raw) {
    final u = raw.trim().toLowerCase().split('?').first;
    return u.endsWith('.svg') || u.contains('.svg%');
  }

  @override
  Widget build(BuildContext context) {
    final raw = url.trim();
    if (raw.isEmpty) return _placeholder();
    final normalized = normalizeImageUrl(raw);
    if (!isNetworkImageUrl(normalized)) return _placeholder();

    if (isSvgUrl(normalized) || isSvgUrl(raw)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size,
          height: size,
          color: Pal.soft,
          alignment: Alignment.center,
          child: SvgPicture.network(
            normalized,
            width: size * 0.72,
            height: size * 0.72,
            fit: BoxFit.contain,
            placeholderBuilder: (_) => _tile(),
            // Wikimedia and some CDNs reject empty UA.
            headers: kImageHeaders,
          ),
        ),
      );
    }

    return SmartImage(
      raw,
      name: name,
      width: size,
      height: size,
      radius: radius,
    );
  }

  Widget _tile() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Pal.soft,
          borderRadius: BorderRadius.circular(radius),
        ),
      );

  Widget _placeholder() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Pal.soft,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        Icons.android,
        size: size * 0.5,
        color: Pal.mute,
      ),
    );
  }
}
