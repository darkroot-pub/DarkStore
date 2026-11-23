import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/supabase/sb.dart';

/// Finds out WHY the phone says "DarkStore runtime exception / is experiencing crashes".
///
/// Until now the app swallowed every uncaught error and kept no trace of a crash, so a report like
/// that left nothing to fix. This keeps a tiny record on the phone and sends it to the
/// `app_crashes` table on the next start:
///  * **unclean_exit**: the app was on screen and the process vanished without going to the
///    background first (the phone killed it for memory, or a native crash). The record says which
///    screen, how much memory the app used, how much was in the picture cache and whether the
///    phone had warned about low memory.
///  * **native_exception**: an Android-level (Kotlin/Java) crash, with its stack trace, written by
///    `MainActivity` just before the process died.
///  * Uncaught Dart errors seen before the exit are attached to the record.
/// It also frees the picture cache when Android reports low memory, which is the usual way to
/// avoid being killed in the first place.
///
/// Everything is local, tiny (a few KB) and never blocks the UI; sending is best-effort.
class CrashReporter with WidgetsBindingObserver {
  CrashReporter._();
  static final CrashReporter instance = CrashReporter._();

  Directory? _dir;
  final List<Map<String, dynamic>> _errors = [];
  Timer? _tick;
  bool _clean = false;
  int _pressure = 0;
  int _startMs = 0;
  String _version = '';
  String _device = '';

  /// Current screen path; set from the router (see main.dart).
  String screen = '';

  File get _session => File('${_dir!.path}/ds_session.json');
  File get _pending => File('${_dir!.path}/ds_crash_pending.json');
  File get _native => File('${_dir!.path}/ds_native_crash.txt');

  /// Call once, after the first frame (it does a little file work).
  Future<void> init() async {
    try {
      _dir = await getApplicationSupportDirectory();
      _startMs = DateTime.now().millisecondsSinceEpoch;
      await _readIdentity();
      await _collectPrevious();
      _clean = false;
      _flush();
      WidgetsBinding.instance.addObserver(this);
      _tick = Timer.periodic(const Duration(seconds: 20), (_) => _flush());
      // send what the last run left behind, once the app is calm
      Timer(const Duration(seconds: 25), () => unawaited(_upload()));
    } catch (e) {
      debugPrint('CrashReporter.init: $e');
    }
  }

  Future<void> _readIdentity() async {
    try {
      final p = await PackageInfo.fromPlatform();
      _version = '${p.version} (${p.buildNumber})';
    } catch (_) {}
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      _device = '${a.manufacturer} ${a.model} (Android ${a.version.release}, sdk ${a.version.sdkInt})';
    } catch (_) {}
  }

  /// Called by the global error handlers for every uncaught, non-network error.
  void record(Object error, StackTrace? stack) {
    try {
      final m = '$error';
      final msg = m.length > 300 ? m.substring(0, 300) : m;
      if (_errors.isNotEmpty && _errors.last['m'] == msg) {
        _errors.last['n'] = ((_errors.last['n'] as int?) ?? 1) + 1;
        return;
      }
      final s = '${stack ?? ''}';
      _errors.add({
        't': DateTime.now().millisecondsSinceEpoch,
        'm': msg,
        's': s.length > 1200 ? s.substring(0, 1200) : s,
        'n': 1,
      });
      if (_errors.length > 8) _errors.removeAt(0);
      _flush();
    } catch (_) {}
  }

  // -- lifecycle -----------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Going to the background is a normal way to end (Android may kill a background app at will,
    // that is not a crash). Only a process that vanishes while on screen counts as unclean.
    if (state == AppLifecycleState.resumed) {
      _clean = false;
      _flush();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _clean = true;
      _flush();
    }
  }

  @override
  void didHaveMemoryPressure() {
    _pressure++;
    try {
      final ic = PaintingBinding.instance.imageCache;
      ic.clear();
      ic.clearLiveImages();
    } catch (_) {}
    _flush();
  }

  // -- session file --------------------------------------------------------------------------

  void _flush() {
    final d = _dir;
    if (d == null) return;
    try {
      int rss = 0;
      try {
        rss = ProcessInfo.currentRss ~/ (1024 * 1024);
      } catch (_) {}
      int img = 0;
      try {
        img = PaintingBinding.instance.imageCache.currentSizeBytes ~/ (1024 * 1024);
      } catch (_) {}
      _session.writeAsStringSync(jsonEncode({
        'clean': _clean,
        'start': _startMs,
        'at': DateTime.now().millisecondsSinceEpoch,
        'ver': _version,
        'screen': screen,
        'rss': rss,
        'img': img,
        'pressure': _pressure,
        'errors': _errors,
      }));
    } catch (_) {}
  }

  /// Turns what the previous run left on disk into pending reports.
  Future<void> _collectPrevious() async {
    final reports = <Map<String, dynamic>>[];
    // 1) an Android-level crash written by MainActivity
    try {
      if (_native.existsSync()) {
        final t = _native.readAsStringSync();
        reports.add({
          'kind': 'native_exception',
          'message': t.split('\n').firstWhere((l) => l.contains('Exception') || l.contains('Error'), orElse: () => 'native crash'),
          'stack': t.length > 8000 ? t.substring(0, 8000) : t,
        });
        _native.writeAsStringSync(''); // handled
      }
    } catch (_) {}
    // 2) the process disappeared while the app was on screen
    try {
      if (_session.existsSync()) {
        final j = jsonDecode(_session.readAsStringSync());
        if (j is Map && j['clean'] == false) {
          final errs = (j['errors'] is List) ? (j['errors'] as List) : const [];
          final up = ((j['at'] as num? ?? 0) - (j['start'] as num? ?? 0)).toInt() ~/ 1000;
          reports.add({
            'kind': 'unclean_exit',
            'message': 'App ended while on screen (killed for memory or native crash). '
                'Screen ${j['screen']}, ${j['rss']} MB used, ${j['img']} MB pictures, '
                '${j['pressure']} low-memory warnings, ran ${up}s.',
            'stack': errs.isEmpty ? '' : jsonEncode(errs),
            'screen': '${j['screen'] ?? ''}',
            'rss_mb': (j['rss'] as num?)?.toInt(),
            'extra': {'ver': j['ver'], 'pressure': j['pressure'], 'img_mb': j['img'], 'seconds': up},
          });
        }
      }
    } catch (_) {}
    if (reports.isEmpty) return;
    try {
      final old = _pending.existsSync() ? jsonDecode(_pending.readAsStringSync()) : const [];
      final all = [...(old is List ? old : const []), ...reports];
      _pending.writeAsStringSync(jsonEncode(all.length > 6 ? all.sublist(all.length - 6) : all));
    } catch (_) {}
  }

  Future<void> _upload() async {
    final d = _dir;
    if (d == null) return;
    try {
      if (!_pending.existsSync()) return;
      final raw = jsonDecode(_pending.readAsStringSync());
      if (raw is! List || raw.isEmpty) {
        _pending.deleteSync();
        return;
      }
      final left = <dynamic>[];
      for (final r in raw) {
        if (r is! Map) continue;
        try {
          await Sb.c.from('app_crashes').insert({
            'kind': '${r['kind']}',
            'message': '${r['message'] ?? ''}',
            'stack': '${r['stack'] ?? ''}',
            'screen': '${r['screen'] ?? ''}',
            'rss_mb': r['rss_mb'],
            'extra': r['extra'] ?? {},
            'app_version': _version,
            'device': _device,
            'uid': FirebaseAuth.instance.currentUser?.uid ?? '',
          });
        } catch (_) {
          left.add(r); // try again next start
        }
      }
      if (left.isEmpty) {
        _pending.deleteSync();
      } else {
        _pending.writeAsStringSync(jsonEncode(left));
      }
    } catch (_) {}
  }
}
