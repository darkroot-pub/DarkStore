import 'package:flutter/material.dart';

/// Run-time colour tokens that follow Light / Dark / OLED and the Premium
/// accent. `main.dart` updates the flags before each build and re-keys the
/// widget tree when they change, so every screen picks the new values up.
class Pal {
  Pal._();

  static bool dark = false;
  static bool amoled = false;

  /// Premium accent id: gold | purple | cyan | green | rose | '' (default teal).
  static String accentId = '';

  static Color get surface => dark
      ? (amoled ? const Color(0xFF0E0E10) : const Color(0xFF151B2C))
      : Colors.white;
  static Color get ink =>
      dark ? const Color(0xFFE8ECF4) : const Color(0xFF1A2332);
  static Color get sub =>
      dark ? const Color(0xFFA9B3C5) : const Color(0xFF5A6577);
  static Color get mute =>
      dark ? const Color(0xFF7D879A) : const Color(0xFF8B95A5);
  static Color get field =>
      dark ? const Color(0xFF1E2640) : const Color(0xFFF0F4F8);
  static Color get line =>
      dark ? const Color(0xFF2A3350) : const Color(0xFFE2E8F0);
  static Color get tint =>
      dark ? const Color(0xFF1C3342) : const Color(0xFFD6EEF8);
  static Color get soft =>
      dark ? const Color(0xFF1B2238) : const Color(0xFFE8F0F5);

  static Color get bgTop => dark
      ? (amoled ? Colors.black : const Color(0xFF0B1020))
      : const Color(0xFFC5E8F5);
  static Color get bgMid1 => dark
      ? (amoled ? Colors.black : const Color(0xFF0E1428))
      : const Color(0xFFD8EEF8);
  static Color get bgMid2 => dark
      ? (amoled ? Colors.black : const Color(0xFF121830))
      : const Color(0xFFE8E4F5);
  static Color get bgBottom => dark
      ? (amoled ? Colors.black : const Color(0xFF151B34))
      : const Color(0xFFF3EEFA);

  // ---- Chat (soft colours: pure white blinds in Light mode) ----
  /// Chat cards, composer and search field.
  static Color get chatSurface =>
      dark ? surface : const Color(0xFFF2F7FB);

  /// Bubble of the OTHER person.
  static Color get chatOther =>
      dark ? const Color(0xFF1E2640) : const Color(0xFFF3F7FB);

  /// My bubble: a deeper accent so the white text stays readable.
  static Color get chatMine =>
      dark ? accent : Color.lerp(accent, const Color(0xFF0B2530), 0.14)!;

  /// Deleted-message bubble.
  static Color get chatGone =>
      dark ? const Color(0xFF232B42) : const Color(0xFFE2E9F0);

  /// Store accent: teal by default, Premium members may pick another.
  static Color get accent {
    if (accentId.startsWith('custom:')) {
      final v = int.tryParse(accentId.substring(7), radix: 16);
      if (v != null) return Color(v);
    }
    switch (accentId) {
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
