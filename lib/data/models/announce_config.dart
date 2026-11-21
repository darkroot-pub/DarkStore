import 'dart:convert';
import 'package:flutter/material.dart';

import 'profile_ui_config.dart';

/// An announcement strip at the top of Home, written in the admin panel
/// (`app_config` row `announceConfig`). Optional schedule, colours, a link and an
/// audience. Changing [id] shows it again to people who dismissed the old one.
@immutable
class AnnounceConfig {
  final bool enabled;
  final String id;
  final String text;
  final String emoji;
  final String style; // info | success | warning | promo | custom
  final Color? bg;
  final Color? fg;
  final String linkLabel;
  final String link; // '/route' inside the app, or https://...
  final bool dismissible;
  final String audience; // all | signedIn | guests | premium
  final int startAt;
  final int endAt;

  const AnnounceConfig({
    this.enabled = false,
    this.id = '',
    this.text = '',
    this.emoji = '',
    this.style = 'info',
    this.bg,
    this.fg,
    this.linkLabel = '',
    this.link = '',
    this.dismissible = true,
    this.audience = 'all',
    this.startAt = 0,
    this.endAt = 0,
  });

  /// Switched on, has words, and inside its time window.
  bool get activeNow {
    if (!enabled || text.trim().isEmpty) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (startAt > 0 && now < startAt) return false;
    if (endAt > 0 && now > endAt) return false;
    return true;
  }

  bool showsTo({required bool signedIn, required bool premium}) {
    switch (audience) {
      case 'signedIn':
        return signedIn;
      case 'guests':
        return !signedIn;
      case 'premium':
        return premium;
      default:
        return true;
    }
  }

  /// Colours for the chosen style (custom colours win when the style is `custom`).
  (Color, Color) colors() {
    switch (style) {
      case 'success':
        return (const Color(0xFF0F7B55), Colors.white);
      case 'warning':
        return (const Color(0xFFB7791F), Colors.white);
      case 'promo':
        return (const Color(0xFF6C3CE0), Colors.white);
      case 'custom':
        return (bg ?? const Color(0xFF1F6FEB), fg ?? Colors.white);
      default:
        return (const Color(0xFF1F6FEB), Colors.white);
    }
  }

  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    return t == 'true' || t == '1' ? true : (t == 'false' || t == '0' ? false : d);
  }

  static int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  static String _o(dynamic v, List<String> ok, String d) {
    final t = '${v ?? ''}'.trim();
    return ok.contains(t) ? t : d;
  }

  factory AnnounceConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const AnnounceConfig();
    final text = '${m['text'] ?? ''}'.trim();
    return AnnounceConfig(
      enabled: _b(m['enabled'], false),
      // hashCode changes between process runs; a stable encoding keeps a
      // dismissed strip dismissed after app/runtime updates.
      id: '${m['id'] ?? ''}'.trim().isEmpty
          ? base64Url.encode(utf8.encode(text))
          : '${m['id']}'.trim(),
      text: text.length > 240 ? text.substring(0, 240) : text,
      emoji: '${m['emoji'] ?? ''}'.trim().characters.take(2).toString(),
      style: _o(m['style'], const ['info', 'success', 'warning', 'promo', 'custom'], 'info'),
      bg: ProfileUiConfig.color(m['bg']),
      fg: ProfileUiConfig.color(m['fg']),
      linkLabel: '${m['linkLabel'] ?? ''}'.trim(),
      link: '${m['link'] ?? ''}'.trim(),
      dismissible: _b(m['dismissible'], true),
      audience: _o(m['audience'], const ['all', 'signedIn', 'guests', 'premium'], 'all'),
      startAt: _i(m['startAt']),
      endAt: _i(m['endAt']),
    );
  }
}
