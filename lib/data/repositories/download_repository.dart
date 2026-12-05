import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/errors/app_exception.dart';
import '../../core/services/app_prefs.dart';
import '../../core/utils/google_drive.dart';
import '../../core/utils/link_resolver.dart';
import 'package:crypto/crypto.dart';
import '../models/app_model.dart';
import '../supabase/sb.dart';
import '../orion/orion_models.dart';
import '../orion/orion_service.dart';

/// idle -> downloading -> verifying -> completed (= ready to install)
///      -> installing (handed to Android) -> installed (confirmed by Android,
///      see InstallStatusService; never inferred from a database field).
/// File names come from catalogue data. Keep the dots in normal package names
/// (so existing downloads are still found) but never allow a path separator.
String _safeFileId(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final trimmed = cleaned.replaceFirst(RegExp(r'^\.+'), '');
  return trimmed.isEmpty ? 'app' : trimmed;
}

enum DownloadStatus {
  idle,
  queued,
  downloading,
  paused,
  verifying,
  completed,
  installing,
  failed,
  cancelled
}

class DownloadTask {
  final String appId;
  final String appName;
  final String packageName;
  final String apkUrl;
  final String? localPath;
  final DownloadStatus status;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final String? errorMessage;
  final DateTime updatedAt;

  const DownloadTask({
    required this.appId,
    required this.appName,
    required this.packageName,
    required this.apkUrl,
    this.localPath,
    this.status = DownloadStatus.idle,
    this.progress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
    required this.updatedAt,
  });

  DownloadTask copyWith({
    String? localPath,
    DownloadStatus? status,
    double? progress,
    int? receivedBytes,
    int? totalBytes,
    String? errorMessage,
    DateTime? updatedAt,
  }) {
    return DownloadTask(
      appId: appId,
      appName: appName,
      packageName: packageName,
      apkUrl: apkUrl,
      localPath: localPath ?? this.localPath,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: errorMessage ?? this.errorMessage,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class DownloadRepository extends ChangeNotifier {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    // maximum gap BETWEEN two data chunks (not the total time): a dead
    // connection now fails after 45 s instead of hanging for 30 minutes
    receiveTimeout: const Duration(seconds: 45),
    sendTimeout: const Duration(seconds: 30),
    followRedirects: true,
    maxRedirects: 5,
  ));

  final Map<String, CancelToken> _cancelTokens = {};
  final Map<String, DownloadTask> _tasks = {};
  // Progress arrives hundreds of times a second; screens are told at most
  // ~4 times a second (every notify rebuilds every watching screen).
  DateTime _lastProgressNotify = DateTime.fromMillisecondsSinceEpoch(0);

  Map<String, DownloadTask> get tasks => Map.unmodifiable(_tasks);

  DownloadTask? getTask(String appId) => _tasks[appId];

  /// A download for [appId] is running (or being verified): never start a second one.
  bool isBusy(String appId) {
    final t = _tasks[appId];
    return t != null &&
        (t.status == DownloadStatus.downloading ||
            t.status == DownloadStatus.verifying ||
            t.status == DownloadStatus.queued);
  }

  /// Human wording for every way a download can fail (no raw exception text).
  static String friendlyError(Object e) {
    if (e is DownloadException) return e.message;
    if (e is DioException) {
      // if-chain (not a switch): new Dio versions add enum values and a
      // non-exhaustive switch would stop the build
      final t = e.type;
      if (t == DioExceptionType.connectionTimeout ||
          t == DioExceptionType.sendTimeout ||
          t == DioExceptionType.receiveTimeout ||
          e.message?.toLowerCase().contains('timeout') == true) {
        return 'The connection is too slow or stalled. Check your internet and try again.';
      }
      if (t == DioExceptionType.connectionError || e.error is SocketException) {
        return 'No internet connection. Check your network and try again.';
      }
      if (t == DioExceptionType.badCertificate) {
        return 'A secure connection to the download server could not be made.';
      }
      if (t == DioExceptionType.badResponse) {
        final c = e.response?.statusCode ?? 0;
        if (c == 404 || c == 410) return 'This file is no longer available on the server.';
        if (c == 401 || c == 403) return 'The server refused the download (access denied).';
        if (c >= 500) return 'The download server has a problem right now. Try again later.';
        return 'The download failed (HTTP $c).';
      }
      if (t == DioExceptionType.cancel) return 'Cancelled';
      if (e.error is FileSystemException) {
        return 'Could not save the file. Check that your phone has free storage.';
      }
      return 'The download failed. Please try again.';
    }
    if (e is FileSystemException) {
      return 'Could not save the file. Check that your phone has free storage.';
    }
    return 'The download failed. Please try again.';
  }

  /// Size in bytes of every APK kept in the download folder.
  Future<int> cacheSizeBytes() async {
    final d = Directory(await _downloadDir());
    var total = 0;
    await for (final f in d.list()) {
      if (f is File) total += await f.length();
    }
    return total;
  }

  /// Deletes cached APKs; returns how many bytes were freed.
  Future<int> clearCache() async {
    if (_cancelTokens.isNotEmpty) {
      throw const DownloadException(
          'A download is still running. Wait for it or cancel it first.');
    }
    final d = Directory(await _downloadDir());
    var freed = 0;
    await for (final f in d.list()) {
      if (f is File) {
        freed += await f.length();
        await f.delete();
      }
    }
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith('download_'))) {
      await prefs.remove(k);
    }
    _tasks.removeWhere((_, t) => t.status == DownloadStatus.completed);
    notifyListeners();
    return freed;
  }

  Future<String> _downloadDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final downloadDir = Directory('${dir.path}/downloads');
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    return downloadDir.path;
  }

  Future<void> startDownload(AppModel app) async {
    if (app.apkUrl.isEmpty && !app.isOrion) {
      throw const DownloadException('No APK URL available');
    }

    if (await AppPrefs.instance.wifiOnly()) {
      final nets = await Connectivity().checkConnectivity();
      final onWifi = nets.contains(ConnectivityResult.wifi) ||
          nets.contains(ConnectivityResult.ethernet);
      if (!onWifi) {
        throw const DownloadException(
            'Wi‑Fi only downloads is on. Connect to Wi‑Fi or turn it off in Settings.');
      }
    }

    // Already running: tapping again must not cancel + restart it.
    if (isBusy(app.id)) return;

    final cancelToken = CancelToken();
    _cancelTokens[app.id] = cancelToken;
    bool current() => _cancelTokens[app.id] == cancelToken && !cancelToken.isCancelled;
    // Abort if the user deleted/cancelled while we were awaiting I/O. Throwing a
    // cancel exception routes into the existing catch block, which cleans up the
    // .part file and refuses to re-add a task after the user removed it.
    void keepCurrent() {
      if (!current()) {
        throw DioException(
          requestOptions: RequestOptions(path: app.apkUrl),
          type: DioExceptionType.cancel,
          message: 'Cancelled',
        );
      }
    }

    var task = DownloadTask(
      appId: app.id,
      appName: app.name,
      packageName: app.packageName,
      apkUrl: app.apkUrl,
      // 'queued' = preparing the link / connecting; becomes 'downloading' with the first bytes
      status: DownloadStatus.queued,
      updatedAt: DateTime.now(),
    );
    _tasks[app.id] = task;
    notifyListeners();

    String? partPath;
    try {
      final dir = await _downloadDir();
      final safeName = _safeFileId(
          app.packageName.isNotEmpty ? app.packageName : app.id);
      final filePath = '$dir/$safeName.apk';
      // Download into a .part file: a half-finished download can never be
      // mistaken for a finished APK.
      partPath = '$filePath.part';
      String url;
      String? expectedSha; // published by the release host (Orion/GitHub)
      // Google Drive: go straight to the download address (one round trip less
      // on a slow network). If Google answers with a page instead of the file,
      // the full resolver below takes over once.
      final driveId = GoogleDrive.fileId(app.apkUrl);
      var fastDrive = driveId != null;
      try {
        // Drive / GitHub release / Dropbox / MediaFire / pages with an .apk link / direct links -> real file URL.
        if (app.isOrion) {
          // Orion catalog: pick the real file for this phone's CPU
          // (variants -> direct link -> GitHub/GitLab/Codeberg release).
          final plan = await OrionService.planInstall(app, cancel: cancelToken);
          if (plan.sha256.isNotEmpty) expectedSha = plan.sha256;
          url = plan.direct
              ? plan.url
              : await LinkResolver.resolve(_dio, plan.url, cancel: cancelToken);
        } else {
          url = fastDrive
              ? GoogleDrive.directUrl(driveId!)
              : await LinkResolver.resolve(_dio, app.apkUrl, cancel: cancelToken);
        }
      } on LinkException catch (e) {
        throw DownloadException(e.message);
      } on OrionException catch (e) {
        throw DownloadException(e.message);
      }

      Future<void> fetch(String u) => _dio.download(
        u,
        partPath!,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          // an old / cancelled run must never overwrite a newer one
          if (!current()) return;
          if (total > 0) {
            task = task.copyWith(
              progress: received / total,
              receivedBytes: received,
              totalBytes: total,
              status: DownloadStatus.downloading,
              updatedAt: DateTime.now(),
            );
          } else {
            // size unknown: no fake percentage (the UI shows an indeterminate bar)
            task = task.copyWith(
              receivedBytes: received,
              status: DownloadStatus.downloading,
              updatedAt: DateTime.now(),
            );
          }
          _tasks[app.id] = task;
          final now = DateTime.now();
          if (now.difference(_lastProgressNotify).inMilliseconds >= 250 ||
              (total > 0 && received >= total)) {
            _lastProgressNotify = now;
            notifyListeners();
          }
        },
        options: Options(
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120.0.0.0 Mobile Safari/537.36',
          },
        ),
      );

      await fetch(url);
      if (fastDrive) {
        final pf = File(partPath!);
        var isApk = false;
        if (await pf.exists() && await pf.length() >= 4) {
          final r = await pf.open();
          final h = await r.read(4);
          await r.close();
          isApk = h.length >= 4 && h[0] == 0x50 && h[1] == 0x4B;
        }
        if (!isApk) {
          // quick link returned a Google page (big-file confirm / scan warning): resolve it properly, once
          fastDrive = false;
          await _deleteQuietly(partPath);
          task = task.copyWith(
              status: DownloadStatus.queued,
              progress: 0,
              receivedBytes: 0,
              totalBytes: 0,
              updatedAt: DateTime.now());
          _tasks[app.id] = task;
          notifyListeners();
          try {
            url = await LinkResolver.resolve(_dio, app.apkUrl, cancel: cancelToken);
          } on LinkException catch (e) {
            throw DownloadException(e.message);
          }
          await fetch(url);
        }
      }

      // ---- verifying ----------------------------------------------------
      keepCurrent();
      task = task.copyWith(status: DownloadStatus.verifying, updatedAt: DateTime.now());
      _tasks[app.id] = task;
      notifyListeners();

      final part = File(partPath);
      if (!await part.exists() || await part.length() < 1000) {
        throw const DownloadException('Downloaded file is invalid or empty');
      }
      keepCurrent();
      if (task.totalBytes > 0 && await part.length() != task.totalBytes) {
        throw const DownloadException(
            'The download was incomplete. Please try again.');
      }
      // An APK is a ZIP ("PK"). A web page here means the host (e.g. Drive) refused the file.
      final raf = await part.open();
      final head = await raf.read(4);
      await raf.close();
      keepCurrent();
      if (head.length < 4 || head[0] != 0x50 || head[1] != 0x4B) {
        throw const DownloadException(
            'The link did not return an APK file (it returned a web page). Check that the file is shared as "Anyone with the link".');
      }
      if (expectedSha != null) {
        final got = (await sha256.bind(part.openRead()).first).toString();
        keepCurrent();
        if (got != expectedSha) {
          throw const DownloadException(
              'The downloaded file does not match the publisher\'s checksum, so it was discarded. Please try again.');
        }
      }
      keepCurrent();
      final out = File(filePath);
      if (await out.exists()) await out.delete();
      await part.rename(filePath);

      keepCurrent();
      _tasks[app.id] = task.copyWith(
        localPath: filePath,
        progress: 1.0,
        status: DownloadStatus.completed,
        updatedAt: DateTime.now(),
      );
      notifyListeners();
      _countDownload(app);

      final prefs = await SharedPreferences.getInstance();
      keepCurrent();
      await prefs.setString(
          'download_${app.id}',
          jsonEncode({
            'path': filePath,
            'name': app.name,
            'package': app.packageName,
          }));

      if (await AppPrefs.instance.autoInstall()) {
        keepCurrent();
        await installApk(app.id);
      }
    } catch (e) {
      await _deleteQuietly(partPath);
      // Pressing Cancel is not an error: no message, back to the normal button.
      final cancelled = (e is DioException && CancelToken.isCancel(e)) ||
          cancelToken.isCancelled;
      if (cancelled) {
        if (_cancelTokens[app.id] == cancelToken) {
          _tasks[app.id] = task.copyWith(
            status: DownloadStatus.cancelled,
            errorMessage: null,
            updatedAt: DateTime.now(),
          );
          notifyListeners();
        }
        return;
      }
      final msg = friendlyError(e);
      debugPrint('download failed for ${app.id}: $e');
      if (_cancelTokens[app.id] == cancelToken) {
        _tasks[app.id] = task.copyWith(
          status: DownloadStatus.failed,
          errorMessage: msg,
          updatedAt: DateTime.now(),
        );
        notifyListeners();
      }
      throw DownloadException(msg);
    } finally {
      if (_cancelTokens[app.id] == cancelToken) _cancelTokens.remove(app.id);
    }
  }

  Future<void> _deleteQuietly(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> cancelDownload(String appId) async {
    final token = _cancelTokens[appId];
    if (token != null && !token.isCancelled) {
      token.cancel('User cancelled');
    }
    _cancelTokens.remove(appId);
    final existing = _tasks[appId];
    if (existing != null &&
        (existing.status == DownloadStatus.downloading ||
            existing.status == DownloadStatus.queued ||
            existing.status == DownloadStatus.verifying)) {
      _tasks[appId] = existing.copyWith(
        status: DownloadStatus.cancelled,
        errorMessage: null,
        updatedAt: DateTime.now(),
      );
      notifyListeners();
    }
  }

  Future<void> installApk(String appId) async {
    final task = _tasks[appId];
    if (task == null || task.localPath == null) {
      throw const DownloadException('No completed download found');
    }
    final file = File(task.localPath!);
    if (!await file.exists()) {
      throw const DownloadException('APK file missing');
    }
    // Handed to Android's installer. "Installed" is only ever shown after
    // Android confirms it (InstallStatusService), never from this state.
    _tasks[appId] = task.copyWith(
        status: DownloadStatus.installing, updatedAt: DateTime.now());
    notifyListeners();
    final result = await OpenFilex.open(task.localPath!);
    if (result.type != ResultType.done) {
      _tasks[appId] = task.copyWith(
          status: DownloadStatus.completed, updatedAt: DateTime.now());
      notifyListeners();
      final r = result.type == ResultType.permissionDenied
          ? 'Allow "Install unknown apps" for Dark Store in Settings, then tap Install again.'
          : 'Could not open the installer (${result.message}).';
      throw DownloadException(r);
    }
  }

  /// Back from the installer: the file is ready again (the installed state is
  /// read from Android, not from here).
  void settleAllInstalls() {
    for (final id in _tasks.keys.toList()) {
      settleInstall(id);
    }
  }

  /// Tells the server one more person downloaded this app (counted once per person).
  /// Fire and forget: a failure here must never touch the download itself.
  void _countDownload(AppModel app) {
    if (app.isFdroid || app.isOrion || app.id.isEmpty) return;
    () async {
      try {
        await Sb.c.rpc('record_app_download', params: {'p_app_id': app.id});
      } catch (_) {}
    }();
  }

  void settleInstall(String appId) {
    final t = _tasks[appId];
    if (t != null && t.status == DownloadStatus.installing) {
      _tasks[appId] = t.copyWith(status: DownloadStatus.completed, updatedAt: DateTime.now());
      notifyListeners();
    }
  }

  Future<void> deleteDownload(String appId) async {
    await cancelDownload(appId);
    final task = _tasks[appId];
    if (task?.localPath != null) {
      final file = File(task!.localPath!);
      if (await file.exists()) {
        await file.delete();
      }
    }
    _tasks.remove(appId);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('download_$appId');
  }

  Future<void> restoreCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('download_'));
    for (final key in keys) {
      final raw = prefs.getString(key);
      if (raw == null) continue;

      // New format is a small JSON object; older builds stored a bare path.
      String path = raw;
      String name = '';
      String package = '';
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          path = decoded['path']?.toString() ?? '';
          name = decoded['name']?.toString() ?? '';
          package = decoded['package']?.toString() ?? '';
        }
      } catch (_) {
        // Bare path from an older build — keep the original value.
      }
      if (path.isEmpty) continue;

      final appId = key.replaceFirst('download_', '');
      // Never overwrite an in-flight download with a restored "completed" row.
      if (_tasks.containsKey(appId)) continue;

      final file = File(path);
      if (!await file.exists()) {
        await prefs.remove(key);
        continue;
      }
      _tasks[appId] = DownloadTask(
        appId: appId,
        appName: name.isEmpty ? appId : name,
        packageName: package,
        apkUrl: '',
        localPath: path,
        status: DownloadStatus.completed,
        progress: 1.0,
        updatedAt: DateTime.now(),
      );
    }
    notifyListeners();
  }

  void pauseDownload(String appId) {
    final token = _cancelTokens[appId];
    token?.cancel('paused');
    _cancelTokens.remove(appId);
    final task = _tasks[appId];
    if (task != null) {
      _tasks[appId] = task.copyWith(
        status: DownloadStatus.paused,
        updatedAt: DateTime.now(),
      );
      notifyListeners();
    }
  }

  Future<void> resumeDownload(AppModel app) async {
    final task = _tasks[app.id];
    if (task == null) {
      await startDownload(app);
      return;
    }
    await startDownload(app);
  }

}
