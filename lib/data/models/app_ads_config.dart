bool _b(Object? v, bool d) => v is bool ? v : (v is num ? v != 0 : (v is String ? v.toLowerCase() == 'true' : d));

/// appAds/{appId} — controlled from the admin app, no APK release needed.
class AppAdsConfig {
  final bool adsEnabled;
  final bool availableForInstall;
  final bool unlockableByRewardedAd;
  final int appsPerReward;

  /// New version of the app -> people who unlocked an older version watch an ad again.
  final bool relockOnUpdate;

  /// "Reset for everyone": unlocks made before this moment no longer count (null = never reset).
  final DateTime? resetAt;
  const AppAdsConfig({
    this.adsEnabled = false,
    this.availableForInstall = true,
    this.unlockableByRewardedAd = true,
    this.appsPerReward = 3,
    this.relockOnUpdate = false,
    this.resetAt,
  });
  factory AppAdsConfig.fromMap(Map<dynamic, dynamic> m) => AppAdsConfig(
        adsEnabled: _b(m['adsEnabled'], false),
        availableForInstall: _b(m['availableForInstall'], true),
        unlockableByRewardedAd: _b(m['unlockableByRewardedAd'], true),
        appsPerReward: (m['appsPerReward'] is num ? (m['appsPerReward'] as num).toInt() : 3).clamp(1, 10),
        relockOnUpdate: _b(m['relockOnUpdate'], false),
        resetAt: m['resetAt'] is DateTime ? m['resetAt'] as DateTime : DateTime.tryParse('${m['resetAt'] ?? ''}'),
      );
}

/// adsConfig — placement ids etc. (public ids only; secrets live on the server).
class AdsGlobalConfig {
  final bool enabled;
  final String gameId;
  final String placementId;
  final bool testMode;

  /// Ads for apps from other sources: OFF by default (those apps install freely), the admin can switch each source ON.
  final bool orionAds;
  final bool fdroidAds;
  const AdsGlobalConfig({
    this.enabled = true,
    this.gameId = '',
    this.placementId = 'BP_Rewarded_Android',
    this.testMode = true,
    this.orionAds = false,
    this.fdroidAds = false,
  });
  factory AdsGlobalConfig.fromMap(Map<dynamic, dynamic> m) => AdsGlobalConfig(
        enabled: _b(m['enabled'], true),
        gameId: (m['unityGameId'] ?? '800408578').toString(),
        placementId: (m['rewardedPlacementId'] ?? 'BP_Rewarded_Android').toString(),
        testMode: _b(m['testMode'], true),
        orionAds: _b(m['orionAds'], false),
        fdroidAds: _b(m['fdroidAds'], false),
      );
}
