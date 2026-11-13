import 'package:flutter/material.dart';

/// Look of the profile card on the "Your account" page. The admin panel edits it
/// (`app_config` row `profileUiConfig`), so the design can change without a new app
/// build. Every value has a default that equals the built-in design, so a missing or
/// half-filled config never breaks anything.
@immutable
class ProfileUiConfig {
  // banner
  final String bannerStyle; // gradient | solid | image | none
  final Color? bannerColorA;
  final Color? bannerColorB;
  final bool premiumBanner; // Premium members keep the gold banner
  final String bannerImage;
  final double bannerHeight;
  final bool bannerBlobs;
  // avatar
  final String avatarShape; // circle | rounded | square
  final double avatarSize;
  final String ringStyle; // auto | accent | color | none
  final Color? ringColor;
  // card
  final Color? cardColor;
  final double cardRadius;
  final bool cardShadow;
  // text
  final String align; // center | start
  final double nameSize;
  final Color? nameColor;
  final String tagline;
  // what is shown
  final bool showEmail;
  final bool showBadges;
  final bool showStats;
  final bool showBio;
  final bool showLocation;
  final bool showLinks;
  final bool showVerified;
  // styles
  final String statsStyle; // tiles | plain | outlined
  final String badgeStyle; // soft | solid | outlined

  const ProfileUiConfig({
    this.bannerStyle = 'gradient',
    this.bannerColorA,
    this.bannerColorB,
    this.premiumBanner = true,
    this.bannerImage = '',
    this.bannerHeight = 116,
    this.bannerBlobs = true,
    this.avatarShape = 'circle',
    this.avatarSize = 88,
    this.ringStyle = 'auto',
    this.ringColor,
    this.cardColor,
    this.cardRadius = 28,
    this.cardShadow = true,
    this.align = 'center',
    this.nameSize = 21,
    this.nameColor,
    this.tagline = '',
    this.showEmail = true,
    this.showBadges = true,
    this.showStats = true,
    this.showBio = true,
    this.showLocation = true,
    this.showLinks = true,
    this.showVerified = true,
    this.statsStyle = 'tiles',
    this.badgeStyle = 'soft',
  });

  bool get centered => align != 'start';

  /// Width of the avatar including its ring.
  double get outerSize => ringStyle == 'none' ? avatarSize + 8 : avatarSize + 16;
  bool get hasBanner => bannerStyle != 'none' && bannerHeight > 0;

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
    if (x == null) return d;
    return x.clamp(lo, hi).toDouble();
  }

  static String _o(dynamic v, List<String> ok, String d) {
    final t = '${v ?? ''}'.trim().toLowerCase();
    return ok.contains(t) ? t : d;
  }

  /// `#RRGGBB`, `RRGGBB` or `AARRGGBB`; anything else (or empty) = null = "use the default".
  static Color? color(dynamic v) {
    var t = '${v ?? ''}'.trim().replaceAll('#', '');
    if (t.length == 6) t = 'FF$t';
    if (t.length != 8) return null;
    final n = int.tryParse(t, radix: 16);
    return n == null ? null : Color(n);
  }

  factory ProfileUiConfig.fromMap(Map<dynamic, dynamic> m) {
    // "enabled: false" switches the custom design off: everyone sees the built-in one.
    if (!_b(m['enabled'], true)) return const ProfileUiConfig();
    const d = ProfileUiConfig();
    return ProfileUiConfig(
      bannerStyle: _o(m['bannerStyle'], const ['gradient', 'solid', 'image', 'none'], d.bannerStyle),
      bannerColorA: color(m['bannerColorA']),
      bannerColorB: color(m['bannerColorB']),
      premiumBanner: _b(m['premiumBanner'], d.premiumBanner),
      bannerImage: '${m['bannerImage'] ?? ''}'.trim(),
      bannerHeight: _n(m['bannerHeight'], d.bannerHeight, 0, 220),
      bannerBlobs: _b(m['bannerBlobs'], d.bannerBlobs),
      avatarShape: _o(m['avatarShape'], const ['circle', 'rounded', 'square'], d.avatarShape),
      avatarSize: _n(m['avatarSize'], d.avatarSize, 56, 128),
      ringStyle: _o(m['ringStyle'], const ['auto', 'accent', 'color', 'none'], d.ringStyle),
      ringColor: color(m['ringColor']),
      cardColor: color(m['cardColor']),
      cardRadius: _n(m['cardRadius'], d.cardRadius, 0, 44),
      cardShadow: _b(m['cardShadow'], d.cardShadow),
      align: _o(m['align'], const ['center', 'start'], d.align),
      nameSize: _n(m['nameSize'], d.nameSize, 14, 34),
      nameColor: color(m['nameColor']),
      tagline: '${m['tagline'] ?? ''}'.trim(),
      showEmail: _b(m['showEmail'], d.showEmail),
      showBadges: _b(m['showBadges'], d.showBadges),
      showStats: _b(m['showStats'], d.showStats),
      showBio: _b(m['showBio'], d.showBio),
      showLocation: _b(m['showLocation'], d.showLocation),
      showLinks: _b(m['showLinks'], d.showLinks),
      showVerified: _b(m['showVerified'], d.showVerified),
      statsStyle: _o(m['statsStyle'], const ['tiles', 'plain', 'outlined'], d.statsStyle),
      badgeStyle: _o(m['badgeStyle'], const ['soft', 'solid', 'outlined'], d.badgeStyle),
    );
  }
}
