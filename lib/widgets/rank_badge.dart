import 'package:flutter/material.dart';

/// Rank marker for ranked shelves ("Most popular" 1, 2, 3 ...).
///
/// Drawn in code, so there is no image to download, nothing to cache and it stays sharp at every
/// density and in dark mode. It is a small metallic corner tab that sits flush in the top-left
/// corner of the card (the card clips it to its own rounded corner), so it never floats over the
/// app icon:
///  * 1 = gold, 2 = silver, 3 = bronze (soft vertical sheen + a bright hairline on the lower edge)
///  * 4 and up = a calm slate tab, so the top three stand out
/// The numeral is dark on the metals and white on slate, both above 4.5:1 contrast.
class RankBadge extends StatelessWidget {
  final int rank;

  const RankBadge(this.rank, {super.key});

  static const double width = 28;
  static const double height = 22;

  static const _gold = [Color(0xFFFFE08A), Color(0xFFF5B82E), Color(0xFFD38A0A)];
  static const _silver = [Color(0xFFF7F9FC), Color(0xFFC3CCD8), Color(0xFF98A4B3)];
  static const _bronze = [Color(0xFFF6C08F), Color(0xFFD9893F), Color(0xFFA9601F)];
  static const _slate = [Color(0xFF5B6678), Color(0xFF3F4959), Color(0xFF2F3745)];

  static List<Color> _colors(int r) => switch (r) {
        1 => _gold,
        2 => _silver,
        3 => _bronze,
        _ => _slate,
      };

  static Color _ink(int r) => switch (r) {
        1 => const Color(0xFF4A2E00),
        2 => const Color(0xFF26303D),
        3 => const Color(0xFF3A1D04),
        _ => Colors.white,
      };

  @override
  Widget build(BuildContext context) {
    final c = _colors(rank);
    final medal = rank <= 3;
    return Semantics(
      container: true,
      label: 'Rank $rank',
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              bottomRight: Radius.circular(12),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: c,
              stops: const [0, .5, 1],
            ),
            border: Border(
              bottom: BorderSide(color: Colors.white.withOpacity(medal ? .55 : .18), width: .8),
              right: BorderSide(color: Colors.white.withOpacity(medal ? .35 : .12), width: .8),
            ),
            boxShadow: [
              BoxShadow(
                color: c.last.withOpacity(.35),
                blurRadius: 5,
                offset: const Offset(1, 1.5),
              ),
            ],
          ),
          child: Align(
            alignment: const Alignment(-.12, -.1),
            child: Text(
              '$rank',
              maxLines: 1,
              style: TextStyle(
                fontSize: rank >= 10 ? 11 : 12.5,
                fontWeight: FontWeight.w900,
                height: 1,
                letterSpacing: rank >= 10 ? -.4 : 0,
                color: _ink(rank),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
