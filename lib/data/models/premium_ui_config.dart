import 'package:flutter/material.dart';

/// Icons the admin can pick by name (kept small on purpose: icon fonts are tree-shaken).
const Map<String, IconData> kPremiumIcons = {
  'star': Icons.star_rounded,
  'crown': Icons.workspace_premium_rounded,
  'diamond': Icons.diamond_rounded,
  'bolt': Icons.bolt_rounded,
  'heart': Icons.favorite_rounded,
  'shield': Icons.shield_rounded,
  'rocket': Icons.rocket_launch_rounded,
  'gift': Icons.card_giftcard_rounded,
  'check': Icons.check_circle_rounded,
  'lock': Icons.lock_rounded,
  'palette': Icons.palette_rounded,
  'chat': Icons.chat_bubble_rounded,
  'download': Icons.download_rounded,
  'bookmark': Icons.bookmark_rounded,
  'speed': Icons.speed_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'support': Icons.support_agent_rounded,
  'filter': Icons.filter_alt_rounded,
  'note': Icons.edit_note_rounded,
  'ad_off': Icons.block_rounded,
  'verified': Icons.verified_rounded,
  'trophy': Icons.emoji_events_rounded,
  'fire': Icons.local_fire_department_rounded,
  'key': Icons.vpn_key_rounded,
};

IconData premiumIcon(String name, IconData fallback) => kPremiumIcons[name.trim().toLowerCase()] ?? fallback;

/// One benefit line / tile.
@immutable
class PremiumPerk {
  final String icon, title, desc;
  const PremiumPerk(this.icon, this.title, this.desc);
}

/// A free-form block the admin can place on the Premium card.
@immutable
class PremiumBlock {
  final String type; // text | image | button | divider | space
  final String place; // top | afterBenefits | bottom
  final String title, text, imageUrl, link, buttonText, icon, align;
  final Color? color;
  final double size, height;
  final bool bold, premiumOnly, freeOnly;
  const PremiumBlock({
    required this.type,
    required this.place,
    this.title = '',
    this.text = '',
    this.imageUrl = '',
    this.link = '',
    this.buttonText = '',
    this.icon = '',
    this.align = 'start',
    this.color,
    this.size = 13,
    this.height = 120,
    this.bold = false,
    this.premiumOnly = false,
    this.freeOnly = false,
  });
}

/// The admin-designed Premium card (`app_config` row `premiumUiConfig`). Every field has the built-in
/// design as its default, so a missing / half-filled config changes nothing and can never break the screen.
@immutable
class PremiumUiConfig {
  final bool custom; // false = the built-in card, untouched
  // card
  final String cardStyle; // tint | gradient | glass | solid | outline
  final Color? colorA, colorB, borderColor, textColor, accent;
  final double angle, radius, borderWidth, padding, bgOpacity;
  final bool shadow, glow;
  final String bgImage;
  // header
  final String title, icon, badgeActive, badgeInactive, titleAlign;
  final double titleSize;
  final bool showBadge;
  final String introActive, introFree;
  // benefits
  final String benefitsTitle, benefitsLayout; // list | grid | chips
  final List<PremiumPerk> perks; // empty = built-in list
  final bool showBenefits;
  // status row + call to action
  final bool showStatus;
  final String statusTitle, statusActive, statusFree;
  final bool ctaShow;
  final String ctaText, ctaLink, ctaStyle; // outlined | filled | text
  // colour engine (members pick their accent)
  final bool engineShow, allowCustomColor;
  final String engineTitle, engineSubtitle;
  final List<(String, Color)> extraSwatches;
  final bool hideBuiltInSwatches;
  // free-form blocks
  final List<PremiumBlock> blocks;

  const PremiumUiConfig({
    this.custom = false,
    this.cardStyle = 'tint',
    this.colorA,
    this.colorB,
    this.borderColor,
    this.textColor,
    this.accent,
    this.angle = 135,
    this.radius = 18,
    this.borderWidth = 1.5,
    this.padding = 16,
    this.bgOpacity = .25,
    this.shadow = false,
    this.glow = false,
    this.bgImage = '',
    this.title = 'DARKSTORE PREMIUM',
    this.icon = 'star',
    this.badgeActive = 'ACTIVE MEMBER',
    this.badgeInactive = 'STANDARD TIER',
    this.titleAlign = 'start',
    this.titleSize = 14,
    this.showBadge = true,
    this.introActive = 'Thank you for being a Premium member! Your badge and highlighted reviews are visible to everyone.',
    this.introFree = 'Premium is never free. Earn it by inviting friends, or get it from the DarkStore admin.',
    this.benefitsTitle = '',
    this.benefitsLayout = 'list',
    this.perks = const [],
    this.showBenefits = true,
    this.showStatus = true,
    this.statusTitle = 'Premium Membership Status',
    this.statusActive = 'Premium features active',
    this.statusFree = 'Locked - invite friends to unlock Premium',
    this.ctaShow = true,
    this.ctaText = 'Invite friends to unlock',
    this.ctaLink = '/referral',
    this.ctaStyle = 'outlined',
    this.engineShow = true,
    this.allowCustomColor = true,
    this.engineTitle = 'PREMIUM CUSTOM STYLING ENGINE',
    this.engineSubtitle = "Change the store's accent and highlight colour everywhere.",
    this.extraSwatches = const [],
    this.hideBuiltInSwatches = false,
    this.blocks = const [],
  });

  // ---- tolerant readers ----
  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    return t == 'true' || t == '1' ? true : (t == 'false' || t == '0' ? false : d);
  }

  static double _n(dynamic v, double d, double lo, double hi) {
    final x = v is num ? v.toDouble() : double.tryParse('$v');
    return x == null ? d : x.clamp(lo, hi).toDouble();
  }

  static String _o(dynamic v, List<String> ok, String d) {
    final t = '${v ?? ''}'.trim().toLowerCase();
    return ok.contains(t) ? t : d;
  }

  static String _s(dynamic v, String d) {
    final t = '${v ?? ''}'.trim();
    return t.isEmpty ? d : t;
  }

  static Color? color(dynamic v) {
    var t = '${v ?? ''}'.trim().replaceAll('#', '');
    if (t.length == 6) t = 'FF$t';
    if (t.length != 8) return null;
    final n = int.tryParse(t, radix: 16);
    return n == null ? null : Color(n);
  }

  static List<Map> _list(dynamic v) => v is List ? [for (final e in v) if (e is Map) e] : const [];

  factory PremiumUiConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty || !_b(m['enabled'], false)) return const PremiumUiConfig();
    const d = PremiumUiConfig();
    return PremiumUiConfig(
      custom: true,
      cardStyle: _o(m['cardStyle'], const ['tint', 'gradient', 'glass', 'solid', 'outline'], d.cardStyle),
      colorA: color(m['colorA']),
      colorB: color(m['colorB']),
      borderColor: color(m['borderColor']),
      textColor: color(m['textColor']),
      accent: color(m['accent']),
      angle: _n(m['angle'], d.angle, 0, 360),
      radius: _n(m['radius'], d.radius, 0, 44),
      borderWidth: _n(m['borderWidth'], d.borderWidth, 0, 6),
      padding: _n(m['padding'], d.padding, 8, 32),
      bgOpacity: _n(m['bgOpacity'], d.bgOpacity * 100, 0, 100) / 100, // the admin stores 0-100
      shadow: _b(m['shadow'], d.shadow),
      glow: _b(m['glow'], d.glow),
      bgImage: '${m['bgImage'] ?? ''}'.trim(),
      title: _s(m['title'], d.title),
      icon: _s(m['icon'], d.icon),
      badgeActive: '${m['badgeActive'] ?? d.badgeActive}'.trim(),
      badgeInactive: '${m['badgeInactive'] ?? d.badgeInactive}'.trim(),
      titleAlign: _o(m['titleAlign'], const ['start', 'center'], d.titleAlign),
      titleSize: _n(m['titleSize'], d.titleSize, 10, 28),
      showBadge: _b(m['showBadge'], d.showBadge),
      introActive: '${m['introActive'] ?? d.introActive}'.trim(),
      introFree: '${m['introFree'] ?? d.introFree}'.trim(),
      benefitsTitle: '${m['benefitsTitle'] ?? ''}'.trim(),
      benefitsLayout: _o(m['benefitsLayout'], const ['list', 'grid', 'chips'], d.benefitsLayout),
      perks: [
        for (final e in _list(m['perks']))
          if ('${e['title'] ?? ''}'.trim().isNotEmpty) PremiumPerk('${e['icon'] ?? ''}', '${e['title']}'.trim(), '${e['desc'] ?? ''}'.trim())
      ],
      showBenefits: _b(m['showBenefits'], d.showBenefits),
      showStatus: _b(m['showStatus'], d.showStatus),
      statusTitle: _s(m['statusTitle'], d.statusTitle),
      statusActive: _s(m['statusActive'], d.statusActive),
      statusFree: _s(m['statusFree'], d.statusFree),
      ctaShow: _b(m['ctaShow'], d.ctaShow),
      ctaText: _s(m['ctaText'], d.ctaText),
      ctaLink: _s(m['ctaLink'], d.ctaLink),
      ctaStyle: _o(m['ctaStyle'], const ['outlined', 'filled', 'text'], d.ctaStyle),
      engineShow: _b(m['engineShow'], d.engineShow),
      allowCustomColor: _b(m['allowCustomColor'], d.allowCustomColor),
      engineTitle: _s(m['engineTitle'], d.engineTitle),
      engineSubtitle: '${m['engineSubtitle'] ?? d.engineSubtitle}'.trim(),
      extraSwatches: [
        for (final e in _list(m['swatches']))
          if (color(e['color']) != null) ('${e['name'] ?? 'Custom'}', color(e['color'])!)
      ],
      hideBuiltInSwatches: _b(m['hideBuiltInSwatches'], d.hideBuiltInSwatches),
      blocks: [
        for (final e in _list(m['blocks']))
          if (const ['text', 'image', 'button', 'divider', 'space'].contains('${e['type']}'.toLowerCase()))
            PremiumBlock(
              type: '${e['type']}'.toLowerCase(),
              place: _o(e['place'], const ['top', 'afterBenefits', 'bottom'], 'bottom'),
              title: '${e['title'] ?? ''}'.trim(),
              text: '${e['text'] ?? ''}'.trim(),
              imageUrl: '${e['imageUrl'] ?? ''}'.trim(),
              link: '${e['link'] ?? ''}'.trim(),
              buttonText: '${e['buttonText'] ?? ''}'.trim(),
              icon: '${e['icon'] ?? ''}'.trim(),
              align: _o(e['align'], const ['start', 'center', 'end'], 'start'),
              color: color(e['color']),
              size: _n(e['size'], 13, 9, 30),
              height: _n(e['height'], 120, 20, 320),
              bold: _b(e['bold'], false),
              premiumOnly: _b(e['premiumOnly'], false),
              freeOnly: _b(e['freeOnly'], false),
            )
      ],
    );
  }
}
