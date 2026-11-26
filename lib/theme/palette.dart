import 'package:flutter/material.dart';

/// One complete set of surface / text colours (light, dark or OLED).
///
/// [Pal] picks a set at run time; `AppTheme` builds the Material themes from the very same sets,
/// so a widget that reads `Pal.surface` and a widget that reads `Theme.of(context)` always agree.
@immutable
class PalSet {
  final Color surface;
  final Color surfaceHi;
  final Color ink;
  final Color sub;
  final Color mute;
  final Color field;
  final Color line;
  final Color tint;
  final Color soft;
  final Color bgTop;
  final Color bgMid1;
  final Color bgMid2;
  final Color bgBottom;
  final Color chatSurface;
  final Color chatOther;
  final Color chatGone;

  const PalSet({
    required this.surface,
    required this.surfaceHi,
    required this.ink,
    required this.sub,
    required this.mute,
    required this.field,
    required this.line,
    required this.tint,
    required this.soft,
    required this.bgTop,
    required this.bgMid1,
    required this.bgMid2,
    required this.bgBottom,
    required this.chatSurface,
    required this.chatOther,
    required this.chatGone,
  });
}

/// Run-time colour tokens that follow Light / Dark / OLED and the Premium
/// accent. `main.dart` updates the flags before each build and re-keys the
/// widget tree when they change, so every screen picks the new values up.
///
/// Contrast (v27): `mute` text is at least 4.5:1 on the surface of its set, and filled controls use
/// [accentFill] (white text on it is at least 4.5:1) instead of the raw [accent], which is too
/// light for white text (teal on white is about 3:1).
class Pal {
  Pal._();

  static bool dark = false;
  static bool amoled = false;

  /// Premium accent id: gold | purple | cyan | green | rose | '' (default teal).
  static String accentId = '';

  static const PalSet light = PalSet(
    surface: Colors.white,
    surfaceHi: Colors.white,
    ink: Color(0xFF1A2332),
    sub: Color(0xFF515C6E),
    mute: Color(0xFF667084),
    field: Color(0xFFF0F4F8),
    line: Color(0xFFE2E8F0),
    tint: Color(0xFFD6EEF8),
    soft: Color(0xFFE8F0F5),
    bgTop: Color(0xFFC5E8F5),
    bgMid1: Color(0xFFD8EEF8),
    bgMid2: Color(0xFFE8E4F5),
    bgBottom: Color(0xFFF3EEFA),
    chatSurface: Color(0xFFF2F7FB),
    chatOther: Color(0xFFF3F7FB),
    chatGone: Color(0xFFE2E9F0),
  );

  static const PalSet night = PalSet(
    surface: Color(0xFF151B2C),
    surfaceHi: Color(0xFF1B2338),
    ink: Color(0xFFE8ECF4),
    sub: Color(0xFFA9B3C5),
    mute: Color(0xFF8791A4),
    field: Color(0xFF1E2640),
    line: Color(0xFF2A3350),
    tint: Color(0xFF1C3342),
    soft: Color(0xFF1B2238),
    bgTop: Color(0xFF0B1020),
    bgMid1: Color(0xFF0E1428),
    bgMid2: Color(0xFF121830),
    bgBottom: Color(0xFF151B34),
    chatSurface: Color(0xFF151B2C),
    chatOther: Color(0xFF1E2640),
    chatGone: Color(0xFF232B42),
  );

  static const PalSet oled = PalSet(
    surface: Color(0xFF0E0E10),
    surfaceHi: Color(0xFF17171A),
    ink: Color(0xFFE8ECF4),
    sub: Color(0xFFA9B3C5),
    mute: Color(0xFF8791A4),
    field: Color(0xFF1E2640),
    line: Color(0xFF2A3350),
    tint: Color(0xFF1C3342),
    soft: Color(0xFF1B2238),
    bgTop: Colors.black,
    bgMid1: Colors.black,
    bgMid2: Colors.black,
    bgBottom: Colors.black,
    chatSurface: Color(0xFF0E0E10),
    chatOther: Color(0xFF1E2640),
    chatGone: Color(0xFF232B42),
  );

  /// The set for a mode; `AppTheme` uses this so it never depends on the run-time flags.
  static PalSet setFor({required bool dark, bool amoled = false}) =>
      dark ? (amoled ? oled : night) : light;

  static PalSet get _s => setFor(dark: dark, amoled: amoled);

  static Color get surface => _s.surface;

  /// Raised surface (sheets, menus, cards above other cards).
  static Color get surfaceHi => _s.surfaceHi;
  static Color get ink => _s.ink;
  static Color get sub => _s.sub;
  static Color get mute => _s.mute;
  static Color get field => _s.field;
  static Color get line => _s.line;
  static Color get tint => _s.tint;
  static Color get soft => _s.soft;

  static Color get bgTop => _s.bgTop;
  static Color get bgMid1 => _s.bgMid1;
  static Color get bgMid2 => _s.bgMid2;
  static Color get bgBottom => _s.bgBottom;

  // ---- Chat (soft colours: pure white blinds in Light mode) ----
  /// Chat cards, composer and search field.
  static Color get chatSurface => _s.chatSurface;

  /// Bubble of the OTHER person.
  static Color get chatOther => _s.chatOther;

  /// My bubble: a deeper accent so the white text stays readable.
  static Color get chatMine =>
      dark ? accentFill : Color.lerp(accent, const Color(0xFF0B2530), 0.14)!;

  /// Deleted-message bubble.
  static Color get chatGone => _s.chatGone;

  /// The accent for a Premium choice in a given mode (no run-time flags involved).
  static Color accentFor(String id, {required bool dark}) {
    if (id.startsWith('custom:')) {
      final v = int.tryParse(id.substring(7), radix: 16);
      if (v != null) return Color(v);
    }
    switch (id) {
      case 'blue':
        return dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
      case 'purple':
        return dark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);
      case 'cyan':
        return dark ? const Color(0xFF22D3EE) : const Color(0xFF0891B2);
      case 'green':
        return dark ? const Color(0xFF34D399) : const Color(0xFF059669);
      case 'rose':
        return dark ? const Color(0xFFF472B6) : const Color(0xFFDB2777);
      case 'gold':
        return dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
      default:
        return const Color(0xFF00A8C5);
    }
  }

  /// Store accent: teal by default, Premium members may pick another.
  static Color get accent => accentFor(accentId, dark: dark);

  // ---- Contrast-safe accent variants ----------------------------------------------------------

  /// WCAG contrast ratio of two opaque colours (1 to 21).
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// [c] darkened until [fg] on it reaches [min] contrast (unchanged when it already does).
  static Color darkenFor(Color c, {Color fg = Colors.white, double min = 4.5}) {
    final hsl = HSLColor.fromColor(c);
    var l = hsl.lightness;
    var out = c;
    for (var i = 0; i < 48 && contrast(out, fg) < min && l > 0.04; i++) {
      l -= 0.02;
      out = hsl.withLightness(l).toColor();
    }
    return out;
  }

  /// [c] lightened until it reaches [min] contrast on [bg] (unchanged when it already does).
  static Color lightenFor(Color c, {required Color bg, double min = 4.5}) {
    final hsl = HSLColor.fromColor(c);
    var l = hsl.lightness;
    var out = c;
    for (var i = 0; i < 48 && contrast(out, bg) < min && l < 0.96; i++) {
      l += 0.02;
      out = hsl.withLightness(l).toColor();
    }
    return out;
  }

  static int _fillKey = -1;
  static Color _fillVal = const Color(0xFF00A8C5);

  /// Background of filled buttons, selected chips and badges that carry WHITE text.
  /// The accent, darkened only as far as needed for 4.5:1 against white.
  static Color get accentFill => fillFor(accent);

  static Color fillFor(Color accent) {
    if (accent.value != _fillKey) {
      _fillKey = accent.value;
      _fillVal = darkenFor(accent);
    }
    return _fillVal;
  }

  /// Text on [accentFill].
  static const Color onAccent = Colors.white;

  /// The accent as TEXT or a thin icon on the normal surface: 4.5:1 in both modes.
  static Color get accentText => accentTextFor(accent, dark: dark, amoled: amoled);

  static Color accentTextFor(Color accent, {required bool dark, bool amoled = false}) {
    final s = setFor(dark: dark, amoled: amoled);
    return dark ? lightenFor(accent, bg: s.surface) : darkenFor(accent, fg: s.surface);
  }

  static Color get gold =>
      dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

  /// Semantic colours, shared by every screen so status never contradicts
  /// itself (success in one place, a different green in another).
  static Color get success =>
      dark ? const Color(0xFF34D399) : const Color(0xFF059669);
  static Color get warning =>
      dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  static Color get danger =>
      dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color get info =>
      dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
  static Color get verified =>
      dark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7);
  static Color get star =>
      dark ? const Color(0xFFFBBF24) : const Color(0xFFE8A317);
}

// ───────────────────────────── Design tokens (v27) ─────────────────────────────────────────────
// One scale for spacing, corner radius, elevation, type and motion, so screens stop inventing
// their own numbers (before: 34 different font sizes and 24 different radii).

/// Spacing on a 4-point grid.
class Sp {
  Sp._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Side gutter of every screen.
  static const double gutter = 16;
}

/// Corner radii: small chips and fields, cards, big sheets, pills.
class Rd {
  Rd._();
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double sheet = 28;
  static const double pill = 999;

  static BorderRadius of(double r) => BorderRadius.circular(r);
  static BorderRadius get card => BorderRadius.circular(lg);
  static BorderRadius get field => BorderRadius.circular(md);
  static BorderRadius get chip => BorderRadius.circular(pill);
}

/// Elevation. Light mode: soft shadows. Dark mode: no shadows (they vanish on dark); a hairline
/// border and a lighter surface carry the depth instead, so use [El.border] together with these.
class El {
  El._();

  static List<BoxShadow> get none => const [];

  /// Resting cards.
  static List<BoxShadow> get card => Pal.dark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF0B2A3A).withOpacity(.06),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ];

  /// Floating things: nav bar, menus, banners.
  static List<BoxShadow> get raised => Pal.dark
      ? const []
      : [
          BoxShadow(
            color: const Color(0xFF0B2A3A).withOpacity(.12),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ];

  /// The hairline that replaces shadows in dark mode (and sharpens cards in light mode).
  static Border get border => Border.all(
        color: Pal.line.withOpacity(Pal.dark ? .9 : .6),
        width: .8,
      );
}

/// Touch target and motion constants.
class Hit {
  Hit._();

  /// Minimum size of anything you tap (Material and Android guideline: 48dp).
  static const double min = 48;
}

class Mo {
  Mo._();
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve out = Curves.easeOutCubic;
  static const Curve inOut = Curves.easeInOutCubic;
}

/// The type scale. Eight steps cover the whole app; weights stay between 500 and 800.
/// Colours come from [Pal], so a style follows light / dark by itself.
class Ty {
  Ty._();

  /// Big screen heads, hero numbers.
  static TextStyle get display => TextStyle(
      fontSize: 28, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.5, color: Pal.ink);

  /// Screen titles.
  static TextStyle get headline => TextStyle(
      fontSize: 22, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.3, color: Pal.ink);

  /// Section titles.
  static TextStyle get title => TextStyle(
      fontSize: 18, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: -.2, color: Pal.ink);

  /// Card and list titles.
  static TextStyle get subtitle =>
      TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w700, color: Pal.ink);

  /// Reading text.
  static TextStyle get body =>
      TextStyle(fontSize: 14, height: 1.45, fontWeight: FontWeight.w500, color: Pal.sub);

  /// Secondary text, chips, meta lines.
  static TextStyle get small =>
      TextStyle(fontSize: 12.5, height: 1.35, fontWeight: FontWeight.w500, color: Pal.sub);

  /// Buttons, tabs, badges.
  static TextStyle get label =>
      TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w700, color: Pal.ink);

  /// Smallest allowed text: counts, captions.
  static TextStyle get caption =>
      TextStyle(fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w600, color: Pal.mute);
}
