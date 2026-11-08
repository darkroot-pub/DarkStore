import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class InstalledPackageInfo {
  final int versionCode;
  final String versionName;
  const InstalledPackageInfo(this.versionCode, this.versionName);
}

class InstallStatusService {
  static const _ch = MethodChannel('com.darkstore.darkroot/packages');

  static Future<bool> isInstalled(String packageName) async {
    if (packageName.isEmpty) return false;
    try {
      final v = await _ch.invokeMethod<bool>('isInstalled', {
        'packageName': packageName,
      });
      return v == true;
    } catch (_) {
      return false;
    }
  }

  static Future<InstalledPackageInfo?> getInstalled(String packageName) async {
    if (packageName.isEmpty) return null;
    try {
      final v = await _ch.invokeMethod<dynamic>('getVersionCode', {
        'packageName': packageName,
      });
      if (v is Map) {
        final code = (v['versionCode'] is int)
            ? v['versionCode'] as int
            : int.tryParse('${v['versionCode']}') ?? 0;
        final name = '${v['versionName'] ?? ''}';
        return InstalledPackageInfo(code, name);
      }
    } catch (_) {}
    return null;
  }

  /// Every installed package -> version, in ONE platform call (fast).
  /// Empty map when the platform cannot answer.
  static Future<Map<String, InstalledPackageInfo>> getAllInstalled() async {
    try {
      final v = await _ch.invokeMethod<dynamic>('getInstalledAll');
      if (v is Map) {
        final out = <String, InstalledPackageInfo>{};
        v.forEach((k, e) {
          if (e is Map) {
            final code = e['versionCode'] is int
                ? e['versionCode'] as int
                : int.tryParse('${e['versionCode']}') ?? 0;
            out['$k'] = InstalledPackageInfo(code, '${e['versionName'] ?? ''}');
          }
        });
        return out;
      }
    } catch (_) {}
    return const {};
  }

  static String _norm(String v) =>
      v.trim().toLowerCase().replaceFirst(RegExp(r'^v'), '');

  /// True when the store build is newer than the installed one: a higher
  /// version code, or (when [allowNameOnly]) the same code with a different
  /// version name — so developers can ship an update by only changing the name.
  static Future<bool> isUpdateAvailable({
    required String packageName,
    required int storeVersionCode,
    required String storeVersionName,
    required InstalledPackageInfo installed,
    bool allowNameOnly = true,
  }) async {
    if (storeVersionCode > installed.versionCode) return true;
    if (!allowNameOnly || storeVersionCode < installed.versionCode) return false;
    final sv = _norm(storeVersionName);
    final iv = _norm(installed.versionName);
    if (sv.isEmpty || iv.isEmpty || sv == iv) return false;
    try {
      // If the user already installed this exact store version and the app's
      // own version name still differs (developer typed another name), stop
      // offering the same update again.
      final p = await SharedPreferences.getInstance();
      final rec = p.getString('iv_$packageName');
      if (rec != null) {
        final parts = rec.split('\u0001');
        if (parts.length == 2 && _norm(parts[0]) == sv && _norm(parts[1]) != iv) {
          return false;
        }
      }
    } catch (_) {}
    return true;
  }

  /// Remembers "store version X was installed over installed name Y".
  static Future<void> recordInstallAttempt(
      String packageName, String storeName, String installedName) async {
    if (packageName.isEmpty) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('iv_$packageName', '$storeName\u0001$installedName');
    } catch (_) {}
  }

  /// install | update | open
  static Future<String> actionFor({
    required String packageName,
    required int storeVersionCode,
    String storeVersionName = '',
    bool allowNameOnly = true,
  }) async {
    final installed = await getInstalled(packageName);
    if (installed == null) return 'install';
    final up = await isUpdateAvailable(
      packageName: packageName,
      storeVersionCode: storeVersionCode,
      storeVersionName: storeVersionName,
      installed: installed,
      allowNameOnly: allowNameOnly,
    );
    return up ? 'update' : 'open';
  }
}
