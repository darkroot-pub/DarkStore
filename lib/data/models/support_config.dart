import 'package:flutter/foundation.dart';

/// Where people go for help, written in the admin panel (`app_config` row
/// `supportConfig`). Every field has a safe default, so the suspension page always
/// shows a working support link even if the row is missing or unreadable.
@immutable
class SupportConfig {
  /// Telegram handle or link, any of: `@name`, `t.me/name`, `https://t.me/name`.
  final String telegram;
  final String email;
  final String website;
  final String privacyUrl;
  final String termsUrl;
  final String extraLabel;
  final String extraUrl;
  final String responseNote; // e.g. "We reply within 24 hours"
  final String suspendTitle;
  final String suspendHelp;
  final bool showOnSuspend;

  const SupportConfig({
    this.telegram = 'https://t.me/davidstha01',
    this.email = '',
    this.website = '',
    this.privacyUrl = '',
    this.termsUrl = '',
    this.extraLabel = '',
    this.extraUrl = '',
    this.responseNote = '',
    this.suspendTitle = '',
    this.suspendHelp = '',
    this.showOnSuspend = true,
  });

  /// `@davidstha01`, `t.me/davidstha01`, `https://t.me/davidstha01` -> the full link.
  static String telegramUrl(String raw) {
    var t = raw.trim();
    if (t.isEmpty) return '';
    if (t.startsWith('@')) return 'https://t.me/${t.substring(1)}';
    final l = t.toLowerCase();
    if (l.startsWith('http://') || l.startsWith('https://')) return t;
    if (l.startsWith('t.me/') || l.startsWith('telegram.me/')) return 'https://$t';
    return 'https://t.me/$t';
  }

  /// Any web address typed without `https://` gets it; only http(s) is accepted.
  static String webUrl(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    final l = t.toLowerCase();
    if (l.startsWith('http://') || l.startsWith('https://')) return t;
    if (l.contains(' ') || !l.contains('.')) return '';
    return 'https://$t';
  }

  String get telegramLink => telegramUrl(telegram);

  /// `@davidstha01` for display.
  String get telegramLabel {
    final u = telegramLink;
    final i = u.lastIndexOf('/');
    return i < 0 || i == u.length - 1 ? u : '@${u.substring(i + 1)}';
  }

  bool get hasTelegram => telegramLink.isNotEmpty;
  bool get hasEmail => email.contains('@') && !email.contains(' ');

  static String _s(dynamic v) => '${v ?? ''}'.trim();

  factory SupportConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const SupportConfig();
    final tg = _s(m['telegram']);
    final show = m['showOnSuspend'];
    return SupportConfig(
      // an empty value keeps the default; the admin turns the button off with showOnSuspend
      telegram: tg.isEmpty ? const SupportConfig().telegram : tg,
      email: _s(m['email']),
      website: webUrl(_s(m['website'])),
      privacyUrl: webUrl(_s(m['privacyUrl'])),
      termsUrl: webUrl(_s(m['termsUrl'])),
      extraLabel: _s(m['extraLabel']),
      extraUrl: webUrl(_s(m['extraUrl'])),
      responseNote: _s(m['responseNote']),
      suspendTitle: _s(m['suspendTitle']),
      suspendHelp: _s(m['suspendHelp']),
      showOnSuspend: show is bool ? show : _s(show).toLowerCase() != 'false',
    );
  }
}
