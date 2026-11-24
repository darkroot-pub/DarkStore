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
    if (name.trim().isNotEmpty) {
      return AppMonogram(name: name, size: size, radius: radius);
    }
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

/// Icon stand-in for an app that has no (or a broken) icon: its first letter on a soft two-tone
/// gradient whose hue comes from the name, so each app keeps the same colour every time. Replaces
/// the grey robot that made cards such as "Picsart Premium" look unfinished.
class AppMonogram extends StatelessWidget {
  final String name;
  final double size;
  final double radius;

  const AppMonogram({
    super.key,
    required this.name,
    this.size = 56,
    this.radius = 12,
  });

  static double _hue(String s) {
    var h = 0;
    for (final u in s.codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return (h % 360).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final n = name.trim();
    final hue = _hue(n);
    final dark = Pal.dark;
    final top = HSLColor.fromAHSL(1, hue, .55, dark ? .34 : .80).toColor();
    final bottom = HSLColor.fromAHSL(1, (hue + 24) % 360, .55, dark ? .24 : .68).toColor();
    final ink = HSLColor.fromAHSL(1, hue, .65, dark ? .85 : .26).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ),
      ),
      child: Text(
        n.isEmpty ? '?' : n.characters.first.toUpperCase(),
        style: TextStyle(
          fontSize: size * .44,
          fontWeight: FontWeight.w900,
          height: 1,
          color: ink,
        ),
      ),
    );
  }
}
