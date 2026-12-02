import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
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
          // Both columns come from sql/03_ads_unlock_rules.sql; before it is run they are simply absent (= off).
          'relockOnUpdate': r['relock_on_update'] == true,
          'resetAt': r['reset_at'],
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

/// One row of user_unlocks: which app, when, and which version of it was current at that moment.
@immutable
class UnlockRow {
  final String appId;
  final DateTime? unlockedAt;
  final int versionCode;
  const UnlockRow(this.appId, {this.unlockedAt, this.versionCode = 0});

  factory UnlockRow.fromMap(Map<dynamic, dynamic> r) {
    final v = r['unlocked_version_code'];
    return UnlockRow(
      Sb.s(r['app_id']),
      unlockedAt: DateTime.tryParse('${r['unlocked_at'] ?? ''}'),
      versionCode: v is num ? v.toInt() : 0,
    );
  }
}

/// Why an old unlock no longer counts (used for the note in the unlock sheet).
enum UnlockWhy { none, newVersion, reset }

/// THE rule, identical to the server's (backend ads_rewards.py -> unlock_valid): an unlock counts until
///  * the admin pressed "Reset for everyone" after it was made, or
///  * [AppAdsConfig.relockOnUpdate] is ON and the app now has a newer version than the one that was unlocked.
UnlockWhy unlockWhy(UnlockRow? row, AppAdsConfig? cfg, int? appVersionCode) {
  if (row == null || cfg == null) return UnlockWhy.none;
  final reset = cfg.resetAt;
  if (reset != null) {
    final at = row.unlockedAt;
    if (at == null || at.isBefore(reset)) return UnlockWhy.reset;
  }
  if (cfg.relockOnUpdate && appVersionCode != null && row.versionCode < appVersionCode) return UnlockWhy.newVersion;
  return UnlockWhy.none;
}

bool unlockStillValid(UnlockRow? row, AppAdsConfig? cfg, int? appVersionCode) =>
    row != null && unlockWhy(row, cfg, appVersionCode) == UnlockWhy.none;

/// Unlock rows of this account (read-only for the app; only the server writes them).
final userUnlockRowsProvider = StreamProvider<Map<String, UnlockRow>>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null || u.isAnonymous) return Stream.value(const <String, UnlockRow>{});
  return Sb.live<Map<String, UnlockRow>>(
    tables: const ['user_unlocks'],
    fetch: () async => await Sb.c.from('user_unlocks').select().eq('uid', u.uid),
    parse: (raw) => {for (final r in Sb.rows(raw)) Sb.s(r['app_id']): UnlockRow.fromMap(r)},
  );
});

/// Current version code of every app, with value equality so a change in an unrelated app field does not
/// recompute the unlock set.
@immutable
class AppVersions {
  final Map<String, int> byId;
  const AppVersions(this.byId);
  @override
  bool operator ==(Object other) => other is AppVersions && mapEquals(byId, other.byId);
  @override
  int get hashCode => Object.hashAll(byId.entries.map((e) => Object.hash(e.key, e.value)));
}

final appVersionsProvider = Provider<AppVersions>((ref) {
  final apps = ref.watch(appsProvider).valueOrNull ?? const <AppModel>[];
  return AppVersions({for (final a in apps) a.id: a.versionCode});
});

/// App ids this account may install right now: stored unlocks that still count (see [unlockWhy]).
/// Survives restarts, logouts and new devices; an admin reset or a new app version changes it live.
final userUnlocksProvider = FutureProvider<Set<String>>((ref) async {
  final rows = await ref.watch(userUnlockRowsProvider.future);
  final cfg = await ref.watch(appAdsProvider.future);
  final versions = ref.watch(appVersionsProvider).byId;
  return {
    for (final e in rows.entries)
      if (unlockStillValid(e.value, cfg[e.key], versions[e.key])) e.key,
  };
});

enum Gate { open, locked, blocked }

/// "orion" / "fdroid" for an app that comes from another source (store ids are prefixed), "" for a DarkStore app.
/// Same rule as the server (ads_rewards.py -> source_of).
String sourceOfId(String appId) => appId.startsWith('orion_')
    ? 'orion'
    : appId.startsWith('fdroid_')
        ? 'fdroid'
        : '';

/// The ads settings that apply to one app. DarkStore apps have their own row (appAds). Orion / F-Droid apps have none:
/// they follow the admin's per-source switch, and one ad unlocks that one app (no bonus apps).
AppAdsConfig? effectiveAdsConfig(String appId, Map<String, AppAdsConfig> cfg, AdsGlobalConfig global) {
  final own = cfg[appId];
  if (own != null) return own;
  if (!global.enabled) return null;
  final s = sourceOfId(appId);
  if ((s == 'orion' && global.orionAds) || (s == 'fdroid' && global.fdroidAds)) {
    return const AppAdsConfig(adsEnabled: true, appsPerReward: 1);
  }
  return null;
}

/// open    -> install normally (Ads OFF, or already unlocked)
/// locked  -> needs the rewarded-ad unlock
/// blocked -> admin made it unavailable (or not unlockable by ad)
Gate gateFor(String appId, Map<String, AppAdsConfig> cfg, Set<String> unlocked) => gateForConfig(appId, cfg[appId], unlocked);

/// [gateFor] for settings that were already worked out (see [effectiveAdsConfig]).
Gate gateForConfig(String appId, AppAdsConfig? c, Set<String> unlocked) {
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
