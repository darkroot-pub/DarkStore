/// Website sharing switches (`app_config` row `siteConfig`, admin panel -> Websites).
/// The database enforces the same limits; this only decides what the app offers.
class SiteConfig {
  final bool enabled;
  final int maxPerUser;
  const SiteConfig({this.enabled = true, this.maxPerUser = 5});

  factory SiteConfig.fromMap(Map<dynamic, dynamic> m) {
    bool b(dynamic v, bool d) => v == null ? d : (v != false && v.toString().toLowerCase() != 'false' && v.toString() != '0');
    final max = int.tryParse('${m['maxPerUser'] ?? ''}') ?? 5;
    return SiteConfig(enabled: b(m['enabled'], true), maxPerUser: max.clamp(1, 50).toInt());
  }
}

/// One switch for the whole store: show download numbers on app pages
/// (`app_config` row `downloadsConfig`, admin panel -> Websites).
class DownloadsConfig {
  final bool show;
  const DownloadsConfig({this.show = true});

  factory DownloadsConfig.fromMap(Map<dynamic, dynamic> m) {
    final v = m['show'];
    final on = v == null ? true : (v != false && v.toString().toLowerCase() != 'false' && v.toString() != '0');
    return DownloadsConfig(show: on);
  }
}
