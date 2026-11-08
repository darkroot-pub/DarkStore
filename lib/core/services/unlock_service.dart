import 'package:firebase_auth/firebase_auth.dart';
import '../../data/supabase/sb.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/app_ads_config.dart';
import '../../data/models/app_model.dart';
import '../utils/providers.dart';

/// Per-app ads settings (appAds/*), live from the database.
final appAdsProvider = StreamProvider<Map<String, AppAdsConfig>>((ref) {
  return Sb.live<Map<String, AppAdsConfig>>(
    tables: const ['app_ads'],
    fetch: () async => await Sb.c.from('app_ads').select(),
    parse: (raw) => {
      for (final r in Sb.rows(raw))
        Sb.s(r['app_id']): AppAdsConfig.fromMap({
          'adsEnabled': r['ads_enabled'] == true,
          'appsPerReward': r['apps_per_reward'] ?? 1,
          'availableForInstall': r['available_for_install'] != false,
          'unlockableByRewardedAd': r['unlockable_by_rewarded_ad'] != false,
        }),
    },
  );
});

final adsGlobalProvider = StreamProvider<AdsGlobalConfig>((ref) {
  return Sb.live<AdsGlobalConfig>(
    tables: const ['app_config'],
    fetch: () async => await Sb.c
        .from('app_config')
        .select('value')
        .eq('key', 'adsConfig')
        .limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      final v = r.isEmpty ? null : r.first['value'];
      return AdsGlobalConfig.fromMap(v is Map ? v : const {});
    },
  );
});

/// App ids this account has unlocked. Stored on the server against the user id, so it
/// survives restarts, logouts and new devices. The app can only READ this node.
final userUnlocksProvider = StreamProvider<Set<String>>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null || u.isAnonymous) return Stream.value(<String>{});
  return Sb.live<Set<String>>(
    tables: const ['user_unlocks'],
    fetch: () async =>
        await Sb.c.from('user_unlocks').select('app_id').eq('uid', u.uid),
    parse: (raw) => {for (final r in Sb.rows(raw)) Sb.s(r['app_id'])},
  );
});

enum Gate { open, locked, blocked }

/// open    -> install normally (Ads OFF, or already unlocked)
/// locked  -> needs the rewarded-ad unlock
/// blocked -> admin made it unavailable (or not unlockable by ad)
Gate gateFor(String appId, Map<String, AppAdsConfig> cfg, Set<String> unlocked) {
  final c = cfg[appId];
  if (c == null) return Gate.open;
  if (!c.availableForInstall) return Gate.blocked;
  if (!c.adsEnabled) return Gate.open;
  if (unlocked.contains(appId)) return Gate.open;
  return c.unlockableByRewardedAd ? Gate.locked : Gate.blocked;
}

/// Locked apps that one more reward could still unlock (same rules as the server).
List<AppModel> lockedEligible(List<AppModel> apps, Map<String, AppAdsConfig> cfg, Set<String> unlocked) => [
      for (final a in apps)
        if (a.isInstallable && gateFor(a.id, cfg, unlocked) == Gate.locked) a,
    ];

bool get isRealUser {
  final u = FirebaseAuth.instance.currentUser;
  return u != null && !u.isAnonymous;
}
