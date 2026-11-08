import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'orion_logic.dart';
import 'orion_models.dart';

/// CPU architecture handling with Orion's labels: ARM64, ARMv7, x64, x86,
/// Universal. Picks the build that matches this phone.
class OrionArch {
  OrionArch._();

  static const universal = 'Universal';
  static const arm64 = 'ARM64';
  static const arm32 = 'ARMv7';
  static const x64 = 'x64';
  static const x86 = 'x86';

  static String detect(String fileName) => determineArch(fileName);

  /// Port of Orion's `normalizeArch` (unknown labels count as Universal).
  static String fromLabel(String? label) {
    final l = (label ?? '').toLowerCase().trim();
    if (l.contains('arm64') || l.contains('aarch64') || l.contains('v8a')) return arm64;
    if (l.contains('armeabi') || l.contains('armv7') || l.contains('v7a') || l == 'arm') {
      return arm32;
    }
    if (l.contains('x86_64') || l.contains('x64') || l.contains('amd64')) return x64;
    if (l.contains('x86') || l.contains('i386') || l.contains('i686')) return x86;
    return universal;
  }

  static String pretty(String arch) => switch (fromLabel(arch)) {
        arm64 => 'ARM64 (64-bit)',
        arm32 => 'ARMv7 (32-bit)',
        x64 => 'x86_64 (64-bit)',
        x86 => 'x86 (32-bit)',
        _ => 'Universal',
      };

  static List<String>? _abis;

  /// Device ABIs as Orion labels, best first (e.g. ARM64, ARMv7).
  static Future<List<String>> deviceAbis() async {
    final c = _abis;
    if (c != null) return c;
    try {
      final info = await DeviceInfoPlugin().androidInfo;
      final out = <String>[];
      for (final a in info.supportedAbis) {
        final l = fromLabel(a);
        if (l != universal && !out.contains(l)) out.add(l);
      }
      if (out.isNotEmpty) return _abis = out;
    } catch (_) {}
    return _abis = const [arm64, arm32];
  }

  /// Higher is better; null = built for another CPU.
  static int? score(String arch, List<String> abis, String preferred) {
    final a = fromLabel(arch);
    int s;
    if (a == universal) {
      s = 50;
    } else {
      final i = abis.indexOf(a);
      if (i < 0) return null;
      s = 100 - i * 10;
    }
    if (preferred.isNotEmpty && a == fromLabel(preferred)) s += 1000;
    return s;
  }

  /// Best of a release's builds: the user's pick, then the matching CPU
  /// (smaller download), then universal. Null when nothing fits this phone.
  static OrionVariant? pickVariant(List<OrionVariant> vs, List<String> abis,
      {String preferred = ''}) {
    OrionVariant? best;
    var top = -1 << 30;
    for (final v in vs) {
      final s = score(v.arch, abis, preferred);
      if (s == null) continue;
      if (best == null || s > top) {
        best = v;
        top = s;
      }
    }
    return best;
  }

  static OrionAsset? pick(List<OrionAsset> assets, List<String> abis,
      {String preferred = ''}) {
    OrionAsset? best;
    var top = -1 << 30;
    for (final a in assets) {
      final name = a.name.toLowerCase();
      if (!name.endsWith('.apk')) continue;
      var s = score(a.arch, abis, preferred);
      if (s == null) continue;
      if (name.contains('debug')) s -= 500;
      if (name.contains('release')) s += 5;
      if (best == null || s > top) {
        best = a;
        top = s;
      }
    }
    return best;
  }

  static Future<String> preferred(String appId) async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString('orion_arch_$appId') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> setPreferred(String appId, String arch) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (arch.isEmpty) {
        await p.remove('orion_arch_$appId');
      } else {
        await p.setString('orion_arch_$appId', arch);
      }
    } catch (_) {}
  }
}
