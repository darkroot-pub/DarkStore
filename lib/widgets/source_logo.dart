import 'package:flutter/material.dart';

/// Small logo tile for a catalogue source. Uses `assets/sources/<name>.png` when you add one, otherwise a
/// coloured badge with an icon (no file needed, never breaks the build or the screen).
class SourceLogo extends StatelessWidget {
  final String assetName; // e.g. 'orion' -> assets/sources/orion.png
  final IconData icon;
  final Color color;
  final double size;
  const SourceLogo({super.key, required this.assetName, required this.icon, required this.color, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withOpacity(.16), borderRadius: BorderRadius.circular(size * .3)),
      child: Icon(icon, size: size * .52, color: color),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * .3),
      child: Image.asset(
        'assets/sources/$assetName.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => badge,
      ),
    );
  }
}
