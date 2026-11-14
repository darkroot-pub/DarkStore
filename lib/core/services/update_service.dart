import 'package:firebase_database/firebase_database.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/models/update_config.dart';

class UpdateService {
  static const _p = 'cached_';

  Future<UpdateConfig?> fetchRemote() async {
    try {
      final snap =
          await FirebaseDatabase.instance.ref('DarkStoreUpdate').get();
      if (!snap.exists || snap.value is! Map) return null;
      final cfg = UpdateConfig.fromMap(snap.value as Map);
      await _cache(cfg);
      return cfg;
    } catch (_) {
      return _fromCache();
    }
  }

  Future<void> _cache(UpdateConfig c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('${_p}latest_version_code', c.latestVersionCode);
    await prefs.setString('${_p}latest_version_name', c.latestVersionName);
    await prefs.setString('${_p}apk_download_url', c.apkDownloadUrl);
    await prefs.setString('${_p}update_title', c.updateTitle);
    await prefs.setString('${_p}update_message', c.updateMessage);
    await prefs.setBool('${_p}force_update', c.forceUpdate);
    await prefs.setInt('${_p}min_version_code', c.minVersionCode);
    await prefs.setString('${_p}release_notes', c.releaseNotes);
    await prefs.setInt('${_p}remind_hours', c.remindHours);
  }

  Future<UpdateConfig?> _fromCache() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getInt('${_p}latest_version_code') ?? 0;
    if (code == 0) return null;
    return UpdateConfig(
      latestVersionCode: code,
      latestVersionName: prefs.getString('${_p}latest_version_name') ?? '',
      apkDownloadUrl: prefs.getString('${_p}apk_download_url') ?? '',
      updateTitle: prefs.getString('${_p}update_title') ?? '',
      updateMessage: prefs.getString('${_p}update_message') ?? '',
      forceUpdate: prefs.getBool('${_p}force_update') ?? false,
      minVersionCode: prefs.getInt('${_p}min_version_code') ?? 0,
      releaseNotes: prefs.getString('${_p}release_notes') ?? '',
      remindHours: prefs.getInt('${_p}remind_hours') ?? 0,
    );
  }

  Future<bool> isUpdateNeeded(UpdateConfig cfg) async {
    final info = await PackageInfo.fromPlatform();
    final currentCode = int.tryParse(info.buildNumber) ?? 0;
    return cfg.latestVersionCode > currentCode;
  }

  /// This phone is below the admin's minimum version: the update cannot be skipped.
  Future<bool> isBelowMinimum(UpdateConfig cfg) async {
    if (cfg.minVersionCode <= 0) return false;
    final info = await PackageInfo.fromPlatform();
    return (int.tryParse(info.buildNumber) ?? 0) < cfg.minVersionCode;
  }

  static String _snoozeKey(UpdateConfig c) => 'update_snooze_${c.latestVersionCode}';

  /// "Later" was tapped less than [UpdateConfig.remindHours] ago for this version.
  Future<bool> isSnoozed(UpdateConfig cfg) async {
    if (cfg.remindHours <= 0 || cfg.forceUpdate) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getInt(_snoozeKey(cfg)) ?? 0;
      return t > 0 && DateTime.now().millisecondsSinceEpoch - t < cfg.remindHours * 3600000;
    } catch (_) {
      return false;
    }
  }

  Future<void> snooze(UpdateConfig cfg) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_snoozeKey(cfg), DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }
}
