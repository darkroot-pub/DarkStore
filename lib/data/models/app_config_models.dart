/// Store-wide offline switch: RTDB `maintenanceConfig`.
class MaintenanceConfig {
  final bool isEnabled;
  final String message;
  const MaintenanceConfig({
    this.isEnabled = false,
    this.message =
        'Dark Store is temporarily offline for maintenance. Please check back soon.',
  });

  factory MaintenanceConfig.fromMap(Map<dynamic, dynamic> m) {
    final raw = m['isEnabled'] ?? m['enabled'];
    final on = raw == true || '$raw'.toLowerCase() == 'true';
    final msg = m['message']?.toString() ?? '';
    return MaintenanceConfig(
      isEnabled: on,
      message: msg.trim().isEmpty ? const MaintenanceConfig().message : msg,
    );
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
