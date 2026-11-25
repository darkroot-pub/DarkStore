/// Store-wide offline switch: `app_config` row `maintenanceConfig` (admin app -> Maintenance).
///
///  * [isEnabled]  the master switch.
///  * [startAt] / [endAt]  optional window in epoch milliseconds (0 = not set). With a start in the
///    future the store keeps working until then; with an end the store opens again by itself.
///    Without either, "on" means blocked right now until an admin turns it off (the old behaviour).
///  * [warnMinutes]  how long before a scheduled start Home shows a "maintenance starts in ..." strip.
///
/// Everyone sees the maintenance page while it is [activeAt], admins included: the admin controls
/// it from the admin app, which is not affected.
class MaintenanceConfig {
  final bool isEnabled;
  final String title;
  final String message;
  final int startAt;
  final int endAt;
  final bool showCountdown;
  final int warnMinutes;

  static const defaultMessage =
      'Dark Store is temporarily offline for maintenance. Please check back soon.';

  const MaintenanceConfig({
    this.isEnabled = false,
    this.title = 'Under maintenance',
    this.message = defaultMessage,
    this.startAt = 0,
    this.endAt = 0,
    this.showCountdown = true,
    this.warnMinutes = 60,
  });

  static int _i(dynamic v) => v is num ? v.toInt() : (int.tryParse('${v ?? ''}') ?? 0);

  static bool _b(dynamic v, bool d) {
    if (v is bool) return v;
    final t = '${v ?? ''}'.toLowerCase();
    if (t == 'true') return true;
    if (t == 'false') return false;
    return d;
  }

  factory MaintenanceConfig.fromMap(Map<dynamic, dynamic> m) {
    final on = _b(m['isEnabled'] ?? m['enabled'], false);
    final msg = m['message']?.toString() ?? '';
    final ttl = m['title']?.toString() ?? '';
    final warn = _i(m['warnMinutes']);
    return MaintenanceConfig(
      isEnabled: on,
      title: ttl.trim().isEmpty ? 'Under maintenance' : ttl.trim(),
      message: msg.trim().isEmpty ? defaultMessage : msg,
      startAt: _i(m['startAt']),
      endAt: _i(m['endAt']),
      showCountdown: _b(m['showCountdown'], true),
      warnMinutes: m.containsKey('warnMinutes') ? warn.clamp(0, 24 * 60).toInt() : 60,
    );
  }

  DateTime? get start => startAt > 0 ? DateTime.fromMillisecondsSinceEpoch(startAt) : null;
  DateTime? get end => endAt > 0 ? DateTime.fromMillisecondsSinceEpoch(endAt) : null;

  /// True while the store must show the maintenance page.
  bool activeAt(DateTime now) {
    if (!isEnabled) return false;
    final t = now.millisecondsSinceEpoch;
    if (startAt > 0 && t < startAt) return false;
    if (endAt > 0 && t >= endAt) return false;
    return true;
  }

  /// A start is coming within [warnMinutes]: Home shows a heads-up strip.
  bool headsUpAt(DateTime now) {
    if (!isEnabled || warnMinutes <= 0 || startAt <= 0) return false;
    final t = now.millisecondsSinceEpoch;
    if (t >= startAt) return false;
    if (endAt > 0 && endAt <= t) return false;
    return startAt - t <= warnMinutes * 60000;
  }

  /// The next moment at which [activeAt] or [headsUpAt] changes, or null when nothing is pending.
  /// The app sets one timer for it, so the page appears / disappears without polling.
  DateTime? nextChange(DateTime now) {
    if (!isEnabled) return null;
    final t = now.millisecondsSinceEpoch;
    final c = <int>[
      if (startAt > 0 && warnMinutes > 0) startAt - warnMinutes * 60000,
      if (startAt > 0) startAt,
      if (endAt > 0) endAt,
    ].where((x) => x > t);
    if (c.isEmpty) return null;
    return DateTime.fromMillisecondsSinceEpoch(c.reduce((a, b) => a < b ? a : b));
  }
}

/// Unity Ads switch: RTDB `unityAdsConfig` (default: OFF, test mode).
class UnityAdsConfig {
  final bool enabled;
  final bool testMode;
  const UnityAdsConfig({this.enabled = false, this.testMode = true});

  factory UnityAdsConfig.fromMap(Map<dynamic, dynamic> m) {
    bool b(dynamic v, bool d) {
      if (v == null) return d;
      if (v is bool) return v;
      return v.toString().toLowerCase() == 'true';
    }

    return UnityAdsConfig(
      enabled: b(m['enabled'], false),
      testMode: b(m['testMode'], true),
    );
  }
}
