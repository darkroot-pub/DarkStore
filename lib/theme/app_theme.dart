import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'palette.dart';

/// Legacy light-mode constants. New code should read `Pal` (colours) and the tokens in
/// `palette.dart` (`Sp`, `Rd`, `El`, `Ty`); this class stays because older screens still use it.
/// v27: the three grey text colours and the inactive nav colour were raised to pass WCAG AA (4.5:1)
/// on white; they used to be 2.9:1 (textTertiary) and 2.6:1 (navInactive).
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
  static const Color textSecondary = Color(0xFF515C6E);
  static const Color textTertiary = Color(0xFF667084);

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
  static const Color navInactive = Color(0xFF667084);
}

/// The single Material 3 theme builder.
///
/// Before v27 the light theme was hand-written, the dark theme was a bare `ColorScheme.fromSeed`
/// and `main.dart` patched both with `copyWith`, so buttons, fields and chips looked different in
/// the two modes and read stale run-time flags. Now one function builds every mode from the same
/// [PalSet] the screens use, so `Theme.of(context)` and `Pal` always agree.
///
/// Contrast rules baked in:
///  * filled controls use [Pal.fillFor] (the accent darkened until white text is at least 4.5:1)
///  * text buttons, links, selected labels and the focus ring use [Pal.accentTextFor]
///    (at least 4.5:1 on the surface in that mode)
///  * unselected field borders and checkbox outlines are at least 3:1 (WCAG 1.4.11)
///  * every button is at least 48dp tall
class AppTheme {
  AppTheme._();

  static final Map<String, ThemeData> _cache = {};

  /// Light theme with the default accent.
  static ThemeData get light => build(brightness: Brightness.light);

  /// Dark theme with the default accent.
  static ThemeData get dark => build(brightness: Brightness.dark);

  /// OLED theme (pure black background) with the default accent.
  static ThemeData get amoled => build(brightness: Brightness.dark, amoled: true);

  /// Builds (and caches) the theme for a mode and Premium accent id ('' = default teal).
  static ThemeData build({
    required Brightness brightness,
    bool amoled = false,
    String accentId = '',
  }) {
    final isDark = brightness == Brightness.dark;
    final key = '${isDark ? (amoled ? 'o' : 'd') : 'l'}|$accentId';
    // A Premium custom colour makes a new key each time it is picked: keep the cache small.
    if (_cache.length > 12 && !_cache.containsKey(key)) _cache.clear();
    return _cache.putIfAbsent(key, () => _make(isDark, isDark && amoled, accentId));
  }

  static ThemeData _make(bool isDark, bool amoled, String accentId) {
    final s = Pal.setFor(dark: isDark, amoled: amoled);
    final accent = Pal.accentFor(accentId, dark: isDark);
    final fill = Pal.fillFor(accent);
    final accentText = Pal.accentTextFor(accent, dark: isDark, amoled: amoled);
    final danger = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final outline = isDark ? const Color(0xFF5E6A85) : const Color(0xFF8A94A6);
    final scaffold = isDark ? s.bgTop : AppColors.background;
    final inverse = isDark ? const Color(0xFFE8ECF4) : const Color(0xFF1E293B);
    final onInverse = isDark ? const Color(0xFF1A2332) : const Color(0xFFF8FAFC);

    final scheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: fill,
      onPrimary: Colors.white,
      primaryContainer: s.tint,
      onPrimaryContainer: s.ink,
      secondary: fill,
      onSecondary: Colors.white,
      secondaryContainer: s.tint,
      onSecondaryContainer: s.ink,
      tertiary: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
      onTertiary: const Color(0xFF1A2332),
      error: danger,
      onError: isDark ? const Color(0xFF3B0A0A) : Colors.white,
      surface: s.surface,
      onSurface: s.ink,
      onSurfaceVariant: s.sub,
      outline: outline,
      outlineVariant: s.line,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
      inverseSurface: inverse,
      onInverseSurface: onInverse,
      inversePrimary: Pal.accentTextFor(accent, dark: !isDark, amoled: false),
      surfaceContainerLowest: s.surface,
      surfaceContainerLow: s.surface,
      surfaceContainer: s.surface,
      surfaceContainerHigh: s.surfaceHi,
      surfaceContainerHighest: s.field,
    );

    final text = _textTheme(s);
    final hairline = BorderSide(color: s.line.withOpacity(isDark ? .9 : .7), width: .8);
    final shapeMd = RoundedRectangleBorder(borderRadius: Rd.of(Rd.md));
    const minBtn = Size(64, Hit.min);

    OutlineInputBorder field(Color c, double w) => OutlineInputBorder(
          borderRadius: Rd.of(16),
          borderSide: BorderSide(color: c, width: w),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      fontFamily: 'Roboto',
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      canvasColor: s.surface,
      textTheme: text,
      primaryTextTheme: text,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: s.ink,
        iconTheme: IconThemeData(color: s.ink),
        actionsIconTheme: IconThemeData(color: s.ink),
        titleTextStyle: text.headlineMedium,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
      ),
      cardTheme: CardTheme(
        color: s.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0xFF0B2A3A),
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: Rd.card, side: hairline),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: Colors.white,
          disabledBackgroundColor: s.ink.withOpacity(.12),
          disabledForegroundColor: s.ink.withOpacity(.38),
          minimumSize: minBtn,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: shapeMd,
          textStyle: text.labelLarge?.copyWith(fontSize: 14.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: fill,
          foregroundColor: Colors.white,
          disabledBackgroundColor: s.ink.withOpacity(.12),
          disabledForegroundColor: s.ink.withOpacity(.38),
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          minimumSize: minBtn,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: shapeMd,
          textStyle: text.labelLarge?.copyWith(fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accentText,
          disabledForegroundColor: s.ink.withOpacity(.38),
          side: BorderSide(color: outline, width: 1),
          minimumSize: minBtn,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: shapeMd,
          textStyle: text.labelLarge?.copyWith(fontSize: 14.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accentText,
          disabledForegroundColor: s.ink.withOpacity(.38),
          minimumSize: const Size(Hit.min, Hit.min),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: shapeMd,
          textStyle: text.labelLarge?.copyWith(fontSize: 14.5),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: fill,
        foregroundColor: Colors.white,
        elevation: isDark ? 0 : 3,
        highlightElevation: isDark ? 0 : 5,
        shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.lg)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? s.field : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: field(outline, 1),
        enabledBorder: field(isDark ? s.line : outline.withOpacity(.55), 1),
        focusedBorder: field(accentText, 2),
        errorBorder: field(danger, 1.4),
        focusedErrorBorder: field(danger, 2),
        disabledBorder: field(s.line.withOpacity(.6), 1),
        hintStyle: TextStyle(color: s.mute, fontSize: 14.5),
        labelStyle: TextStyle(color: s.sub, fontSize: 14.5),
        floatingLabelStyle: TextStyle(color: accentText, fontWeight: FontWeight.w700),
        helperStyle: TextStyle(color: s.sub, fontSize: 12.5),
        errorStyle: TextStyle(color: danger, fontSize: 12.5, fontWeight: FontWeight.w600),
        prefixIconColor: s.sub,
        suffixIconColor: s.sub,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accentText,
        selectionHandleColor: accentText,
        selectionColor: fill.withOpacity(.28),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: s.surface,
        selectedColor: s.tint,
        disabledColor: s.field,
        surfaceTintColor: Colors.transparent,
        side: BorderSide(color: isDark ? s.line : outline.withOpacity(.5), width: 1),
        shape: const StadiumBorder(),
        labelStyle: text.labelLarge,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        checkmarkColor: accentText,
        elevation: 0,
        pressElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: s.tint,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: MaterialStateProperty.resolveWith((st) {
          final on = st.contains(MaterialState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: on ? FontWeight.w800 : FontWeight.w600,
            color: on ? accentText : s.mute,
          );
        }),
        iconTheme: MaterialStateProperty.resolveWith((st) {
          final on = st.contains(MaterialState.selected);
          return IconThemeData(color: on ? accentText : s.mute, size: 24);
        }),
      ),
      tabBarTheme: TabBarTheme(
        labelColor: accentText,
        unselectedLabelColor: s.sub,
        indicatorColor: accentText,
        dividerColor: Colors.transparent,
        labelStyle: text.labelLarge?.copyWith(fontSize: 14),
        unselectedLabelStyle: text.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: s.surfaceHi,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.sheet), side: hairline),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(height: 1.45),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: s.surfaceHi,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: s.surfaceHi,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: outline.withOpacity(.7),
        dragHandleSize: const Size(36, 4),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(Rd.sheet)),
          side: hairline,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inverse,
        contentTextStyle: TextStyle(color: onInverse, fontSize: 14, height: 1.35),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.md)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: s.sub,
        textColor: s.ink,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall?.copyWith(color: s.sub),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        shape: shapeMd,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: MaterialStateProperty.resolveWith(
          (st) => st.contains(MaterialState.selected)
              ? Colors.white
              : (isDark ? const Color(0xFFAAB3C5) : const Color(0xFF6B7587)),
        ),
        trackColor: MaterialStateProperty.resolveWith(
          (st) => st.contains(MaterialState.selected) ? fill : s.field,
        ),
        trackOutlineColor: MaterialStateProperty.resolveWith(
          (st) => st.contains(MaterialState.selected) ? Colors.transparent : outline,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: MaterialStateProperty.resolveWith(
          (st) => st.contains(MaterialState.selected) ? fill : Colors.transparent,
        ),
        checkColor: const MaterialStatePropertyAll(Colors.white),
        side: MaterialStateBorderSide.resolveWith(
          (st) => BorderSide(
            color: st.contains(MaterialState.selected) ? fill : outline,
            width: 1.6,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: Rd.of(5)),
      ),
      radioTheme: RadioThemeData(
        fillColor: MaterialStateProperty.resolveWith(
          (st) => st.contains(MaterialState.selected) ? accentText : outline,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accentText,
        linearTrackColor: s.line,
        refreshBackgroundColor: s.surfaceHi,
      ),
      dividerTheme: DividerThemeData(color: s.line, thickness: 1, space: 1),
      popupMenuTheme: PopupMenuThemeData(
        color: s.surfaceHi,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 6,
        shape: RoundedRectangleBorder(borderRadius: Rd.of(Rd.md), side: hairline),
        textStyle: text.titleMedium,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        textStyle: TextStyle(color: onInverse, fontSize: 12.5, fontWeight: FontWeight.w600),
        decoration: BoxDecoration(color: inverse, borderRadius: Rd.of(Rd.sm)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        radius: const Radius.circular(8),
        thickness: const MaterialStatePropertyAll(4),
        thumbColor: MaterialStatePropertyAll(s.mute.withOpacity(.55)),
      ),
      dividerColor: s.line,
    );
  }

  /// The Material text roles mapped onto the app's type scale (see `Ty` in palette.dart):
  /// display 28, headline 22, title 18, subtitle 15, body 14, small 12.5, label 13, caption 11.5.
  static TextTheme _textTheme(PalSet s) {
    TextStyle t(double size, FontWeight w, Color c, {double h = 1.3, double ls = 0}) =>
        TextStyle(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls);
    return TextTheme(
      displayLarge: t(34, FontWeight.w800, s.ink, h: 1.12, ls: -.6),
      displayMedium: t(30, FontWeight.w800, s.ink, h: 1.14, ls: -.5),
      displaySmall: t(28, FontWeight.w800, s.ink, h: 1.15, ls: -.5),
      headlineLarge: t(26, FontWeight.w800, s.ink, h: 1.18, ls: -.4),
      headlineMedium: t(22, FontWeight.w800, s.ink, h: 1.2, ls: -.3),
      headlineSmall: t(20, FontWeight.w800, s.ink, h: 1.22, ls: -.2),
      titleLarge: t(18, FontWeight.w800, s.ink, h: 1.25, ls: -.2),
      titleMedium: t(15, FontWeight.w700, s.ink),
      titleSmall: t(13.5, FontWeight.w700, s.ink),
      bodyLarge: t(15, FontWeight.w500, s.ink, h: 1.45),
      bodyMedium: t(14, FontWeight.w500, s.sub, h: 1.45),
      bodySmall: t(12.5, FontWeight.w500, s.mute, h: 1.35),
      labelLarge: t(13, FontWeight.w700, s.ink, h: 1.2),
      labelMedium: t(12.5, FontWeight.w700, s.sub, h: 1.2),
      labelSmall: t(11.5, FontWeight.w600, s.mute, h: 1.3),
    );
  }
}
