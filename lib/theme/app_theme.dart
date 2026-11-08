import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // Surfaces (light store UI)
  static const Color background = Color(0xFFE8F4FC);
  static const Color backgroundBottom = Color(0xFFF5F0FF);
  static const Color surface = Colors.white;
  static const Color surfaceSoft = Color(0xFFF0F7FC);
  static const Color surfaceElevated = Color(0xFFE8F0F5);
  static const Color card = Colors.white;

  // Brand
  static const Color primary = Color(0xFF00A8C5);
  static const Color primaryDark = Color(0xFF0088A3);
  static const Color primarySoft = Color(0xFF5BC4D6);
  static const Color primaryVariant = Color(0xFF0088A3);
  static const Color secondary = Color(0xFF1A9BB8);
  static const Color accent = Color(0xFF1A9BB8);
  static const Color onPrimary = Colors.white;

  // Text
  static const Color textPrimary = Color(0xFF1A2332);
  static const Color textSecondary = Color(0xFF5A6577);
  static const Color textTertiary = Color(0xFF8B95A5);

  // UI
  static const Color chipSelected = Color(0xFF00A8C5);
  static const Color chipBg = Colors.white;
  static const Color star = Color(0xFFFFB800);
  static const Color success = Color(0xFF00B894);
  static const Color warning = Color(0xFFFDCB6E);
  static const Color error = Color(0xFFE17055);
  static const Color premiumGold = Color(0xFFC9A227);
  static const Color premiumBg = Color(0xFFFFF8E7);
  static const Color divider = Color(0xFFE2E8F0);
  static const Color navInactive = Color(0xFF9AA3B2);
}

class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        secondary: AppColors.accent,
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.error,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
        ),
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: const CardTheme(
        color: AppColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        hintStyle: const TextStyle(color: AppColors.textTertiary),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primary.withOpacity(0.15),
        labelTextStyle: MaterialStateProperty.resolveWith((s) {
          final selected = s.contains(MaterialState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.navInactive,
          );
        }),
        iconTheme: MaterialStateProperty.resolveWith((s) {
          final selected = s.contains(MaterialState.selected);
          return IconThemeData(
            color: selected ? AppColors.primary : AppColors.navInactive,
            size: 24,
          );
        }),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 22),
        titleLarge: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18),
        titleMedium: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
            fontSize: 15),
        bodyLarge: TextStyle(color: AppColors.textPrimary, fontSize: 15),
        bodyMedium: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        bodySmall: TextStyle(color: AppColors.textTertiary, fontSize: 12),
      ),
    );
  }

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF00A8C5),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF0B1020),
    );
    return base;
  }

  static ThemeData get amoled {
    return dark.copyWith(
      scaffoldBackgroundColor: Colors.black,
    );
  }
}
