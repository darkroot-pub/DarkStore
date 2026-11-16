import 'package:flutter/material.dart';

import 'app_model.dart';
import 'profile_ui_config.dart';

/// Look of the app cards used across the store (shelves, grids, search rows). The admin edits it
/// (`app_config` row `appBoxUiConfig`, admin panel -> App box). Every default equals the built-in
/// card, so a missing, empty or switched-off config shows the original design.
@immutable
class AppBoxConfig {
  // size
  final double width; // card width in a shelf
  final int gridColumns; // columns in the 'see all' grids
  final double logoSize;
  final String logoShape; // rounded | circle | square
  final double logoRadius; // used by 'rounded'
  // card
  final double cardRadius;
  final Color? cardColor;
  final Color? cardColor2; // set = gradient from cardColor to cardColor2
  final double borderWidth;
  final Color? borderColor;
  final String shadow; // none | soft | strong
  // text
  final double nameSize;
  final String nameWeight; // normal | semibold | bold
  final Color? nameColor;
  final int nameLines; // 1 | 2
  final String align; // center | start
  // content
  final bool showSubtitle;
  final bool showRating;
  final String ratingStyle; // text | pill
  final bool showTags; // NEW / HOT / TOP corner label
  final Color? tagColor;

  /// True when the admin has saved a custom design (and it is switched on).
  final bool custom;

  const AppBoxConfig({
    this.width = 112,
    this.gridColumns = 3,
    this.logoSize = 62,
    this.logoShape = 'rounded',
    this.logoRadius = 16,
    this.cardRadius = 20,
    this.cardColor,
    this.cardColor2,
    this.borderWidth = 0,
    this.borderColor,
    this.shadow = 'soft',
    this.nameSize = 12,
    this.nameWeight = 'semibold',
    this.nameColor,
    this.nameLines = 2,
    this.align = 'center',
    this.showSubtitle = true,
    this.showRating = true,
    this.ratingStyle = 'text',
    this.showTags = false,
    this.tagColor,
    this.custom = false,
  });

  bool get centered => align != 'start';

  /// The corner label for an app: NEW (recent), HOT (popular) or TOP (featured); null = none.
  static String? tagFor(AppModel a) => a.isRecent ? 'NEW' : (a.isPopular ? 'HOT' : (a.isFeatured ? 'TOP' : null));

  /// True when the card is taller/wider than the built-in one, so grids and shelves must size
  /// themselves from the card instead of using their old fixed numbers.
  bool get needsExtent =>
      gridColumns != 3 || logoSize != 62 || nameSize != 12 || nameLines != 2 || !showSubtitle || borderWidth > 0 || showTags;

  double get logoRadiusPx {
    switch (logoShape) {
      case 'circle':
        return logoSize / 2;
      case 'square':
        return 0;
      default:
        return logoRadius.clamp(0.0, logoSize / 2).toDouble();
    }
  }

  FontWeight get nameFontWeight {
    switch (nameWeight) {
      case 'normal':
        return FontWeight.w500;
      case 'bold':
        return FontWeight.w800;
      default:
        return FontWeight.w600;
    }
  }

  /// Height of one card (for a grid row), including text scaling.
  double tileHeight(double textScale) {
    final name = nameLines * nameSize * 1.2 + 0.4;
    final sub = showSubtitle || showRating ? 16.0 : 0.0;
    return 12 + logoSize + 8 + name * textScale + (sub > 0 ? 6 + sub * textScale : 0) + 10 + borderWidth * 2 + 6;
  }

  /// Height of a shelf of cards; the built-in 136 when nothing is customised.
  double shelfHeight(double textScale) => needsExtent ? tileHeight(textScale) : 136;

  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    if (t == 'true' || t == '1') return true;
    if (t == 'false' || t == '0') return false;
    return d;
  }

  static double _n(dynamic v, double d, double lo, double hi) {
    final x = v is num ? v.toDouble() : double.tryParse('$v');
    return x == null ? d : x.clamp(lo, hi).toDouble();
  }

  static String _o(dynamic v, List<String> ok, String d) {
    final t = '${v ?? ''}'.trim().toLowerCase();
    return ok.contains(t) ? t : d;
  }

  factory AppBoxConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty || !_b(m['enabled'], true)) return const AppBoxConfig();
    const d = AppBoxConfig();
    return AppBoxConfig(
      width: _n(m['width'], d.width, 96, 170),
      gridColumns: _n(m['gridColumns'], d.gridColumns.toDouble(), 2, 4).round(),
      logoSize: _n(m['logoSize'], d.logoSize, 44, 96),
      logoShape: _o(m['logoShape'], const ['rounded', 'circle', 'square'], d.logoShape),
      logoRadius: _n(m['logoRadius'], d.logoRadius, 0, 48),
      cardRadius: _n(m['cardRadius'], d.cardRadius, 0, 36),
      cardColor: ProfileUiConfig.color(m['cardColor']),
      cardColor2: ProfileUiConfig.color(m['cardColor2']),
      borderWidth: _n(m['borderWidth'], d.borderWidth, 0, 3),
      borderColor: ProfileUiConfig.color(m['borderColor']),
      shadow: _o(m['shadow'], const ['none', 'soft', 'strong'], d.shadow),
      nameSize: _n(m['nameSize'], d.nameSize, 10, 16),
      nameWeight: _o(m['nameWeight'], const ['normal', 'semibold', 'bold'], d.nameWeight),
      nameColor: ProfileUiConfig.color(m['nameColor']),
      nameLines: _n(m['nameLines'], d.nameLines.toDouble(), 1, 2).round(),
      align: _o(m['align'], const ['center', 'start'], d.align),
      showSubtitle: _b(m['showSubtitle'], d.showSubtitle),
      showRating: _b(m['showRating'], d.showRating),
      ratingStyle: _o(m['ratingStyle'], const ['text', 'pill'], d.ratingStyle),
      showTags: _b(m['showTags'], d.showTags),
      tagColor: ProfileUiConfig.color(m['tagColor']),
      custom: true,
    );
  }
}
