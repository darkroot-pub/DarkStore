import 'package:flutter/material.dart';

import 'profile_ui_config.dart';

/// Look of the bottom navigation bar. The admin panel edits it (`app_config` row
/// `navUiConfig`), also for festivals and events: the design can be switched on for a
/// time window (`startAt` / `endAt`, epoch ms, 0 = no limit) and goes back to the
/// built-in bar by itself when the window ends. Every default equals the built-in bar.
@immutable
class NavUiConfig {
  final bool enabled;
  final int startAt;
  final int endAt;
  // shape
  final String style; // floating | docked
  final double height;
  final double radius;
  final double sideMargin;
  final bool shadow;
  final double borderWidth;
  final Color? borderColor;
  // colours
  final Color? barColor;
  final Color? barColor2; // set = gradient from barColor to barColor2
  final Color? pillColor; // selected highlight (default: store accent)
  final Color? selIconColor;
  final Color? iconColor;
  final Color? selLabelColor;
  final Color? labelColor;
  // items
  final String indicator; // pill | line | none
  final double iconSize;
  final String labelMode; // always | selected | never
  final List<String> labels; // 5 entries, '' = default name
  // festive touch
  final String emoji;
  final String emojiPosition; // left | center | right

  const NavUiConfig({
    this.enabled = false,
    this.startAt = 0,
    this.endAt = 0,
    this.style = 'floating',
    this.height = 58,
    this.radius = 32,
    this.sideMargin = 12,
    this.shadow = true,
    this.borderWidth = 0,
    this.borderColor,
    this.barColor,
    this.barColor2,
    this.pillColor,
    this.selIconColor,
    this.iconColor,
    this.selLabelColor,
    this.labelColor,
    this.indicator = 'pill',
    this.iconSize = 22,
    this.labelMode = 'always',
    this.labels = const ['', '', '', '', ''],
    this.emoji = '',
    this.emojiPosition = 'right',
  });

  bool get docked => style == 'docked';

  /// Switched on and inside its time window (if it has one).
  bool get activeNow {
    if (!enabled) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (startAt > 0 && now < startAt) return false;
    if (endAt > 0 && now > endAt) return false;
    return true;
  }

  String labelFor(int i, String fallback) =>
      (i >= 0 && i < labels.length && labels[i].isNotEmpty) ? labels[i] : fallback;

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

  static int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  static String _o(dynamic v, List<String> ok, String d) {
    final t = '${v ?? ''}'.trim().toLowerCase();
    return ok.contains(t) ? t : d;
  }

  static Color? _c(dynamic v) => ProfileUiConfig.color(v);

  factory NavUiConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const NavUiConfig();
    const d = NavUiConfig();
    String lab(int i) {
      final t = '${m['label$i'] ?? ''}'.trim();
      return t.length > 14 ? t.substring(0, 14) : t;
    }

    return NavUiConfig(
      enabled: _b(m['enabled'], true),
      startAt: _i(m['startAt']),
      endAt: _i(m['endAt']),
      style: _o(m['style'], const ['floating', 'docked'], d.style),
      height: _n(m['height'], d.height, 52, 88),
      radius: _n(m['radius'], d.radius, 0, 40),
      sideMargin: _n(m['sideMargin'], d.sideMargin, 0, 32),
      shadow: _b(m['shadow'], d.shadow),
      borderWidth: _n(m['borderWidth'], d.borderWidth, 0, 4),
      borderColor: _c(m['borderColor']),
      barColor: _c(m['barColor']),
      barColor2: _c(m['barColor2']),
      pillColor: _c(m['pillColor']),
      selIconColor: _c(m['selIconColor']),
      iconColor: _c(m['iconColor']),
      selLabelColor: _c(m['selLabelColor']),
      labelColor: _c(m['labelColor']),
      indicator: _o(m['indicator'], const ['pill', 'line', 'none'], d.indicator),
      iconSize: _n(m['iconSize'], d.iconSize, 18, 30),
      labelMode: _o(m['labelMode'], const ['always', 'selected', 'never'], d.labelMode),
      labels: [for (var i = 0; i < 5; i++) lab(i)],
      emoji: '${m['emoji'] ?? ''}'.trim().characters.take(2).toString(),
      emojiPosition: _o(m['emojiPosition'], const ['left', 'center', 'right'], d.emojiPosition),
    );
  }
}
