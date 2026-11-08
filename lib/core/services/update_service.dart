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
    );
  }

  Future<bool> isUpdateNeeded(UpdateConfig cfg) async {
    final info = await PackageInfo.fromPlatform();
    final currentCode = int.tryParse(info.buildNumber) ?? 0;
    return cfg.latestVersionCode > currentCode;
  }
}
