import 'dart:async';
import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../data/orion/orion_logic.dart' show optimizedImageUrl, rawMirrors;
import 'image_url.dart';

/// HTTP client for images: a stalled request gives up instead of spinning
/// forever (Orion: 20 s read timeout).
class _LimitedClient extends http.BaseClient {
  final http.Client _inner = http.Client();
  static const _connect = Duration(seconds: 15);
  static const _idle = Duration(seconds: 20);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final r = await _inner.send(request).timeout(_connect);
    return http.StreamedResponse(
      r.stream.timeout(_idle),
      r.statusCode,
      contentLength: r.contentLength,
      request: r.request,
      headers: r.headers,
      isRedirect: r.isRedirect,
      persistentConnection: r.persistentConnection,
      reasonPhrase: r.reasonPhrase,
    );
  }
}

/// Still used by chat avatars (cached_network_image). Everything else uses
/// [ImageDisk] below.
final CacheManager imageCacheManager = CacheManager(
  Config(
    'darkstoreImages',
    stalePeriod: const Duration(days: 21),
    maxNrOfCacheObjects: 400,
    fileService: HttpFileService(httpClient: _LimitedClient()),
  ),
);

/// Plain-file picture cache (like Coil's disk cache): one file per address in
/// one folder, found with a single `File.existsSync()`. No database, so a
/// cache hit costs microseconds instead of a SQLite query, and the size of the
/// cache is just the size of the folder.
class ImageDisk {
  ImageDisk._();
  static String? _path;
  static Future<void>? _init;
  static final http.Client _client = _LimitedClient();

  // Lowered after on-device testing: the previous 400/300 MB cache made the
  // store a low-memory-kill candidate on a busy phone. This still keeps several
  // hundred bucketed icons/screenshots, without holding ~300 MB on disk.
  static const int _maxBytes = 240 << 20; // trim above this ...
  static const int _keepBytes = 180 << 20; // ... down to this
  static const Duration _maxAge = Duration(days: 30);

  static bool get ready => _path != null;

  static Future<void> init() => _init ??= _doInit();

  static Future<void> _doInit() async {
    try {
      final t = await getTemporaryDirectory();
      final d = Directory('${t.path}/dsimg');
      if (!d.existsSync()) d.createSync(recursive: true);
      _path = d.path;
      // keep the folder tidy once, long after start-up
      Future<void>.delayed(const Duration(seconds: 45), trim);
    } catch (_) {}
  }

  /// FNV-1a (two seeds) -> 16 hex chars; plenty for a few thousand pictures.
  static String _name(String url) {
    var a = 0x811c9dc5, b = 0x01000193 ^ url.length;
    for (final c in url.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
      b = ((b + c) * 0x9E3779B1) & 0xFFFFFFFF;
      b ^= b >> 13;
    }
    return a.toRadixString(16).padLeft(8, '0') + b.toRadixString(16).padLeft(8, '0');
  }

  /// Instant, synchronous lookup (null when not cached or not initialised).
  static File? peek(String url) {
    final p = _path;
    if (p == null) return null;
    final f = File('$p/${_name(url)}');
    return f.existsSync() ? f : null;
  }

  /// Downloads [url] into the cache. Null on any failure.
  static Future<File?> download(String url) async {
    await init();
    final p = _path;
    if (p == null) return null;
    final f = File('$p/${_name(url)}');
    final tmp = File('${f.path}.part');
    try {
      final req = http.Request('GET', Uri.parse(url))..headers.addAll(kImageHeaders);
      final resp = await _client.send(req).timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        await resp.stream.drain<void>();
        return null;
      }
      final ct = (resp.headers['content-type'] ?? '').toLowerCase();
      if (ct.isNotEmpty && !ct.startsWith('image/') && !ct.contains('octet-stream')) {
        await resp.stream.drain<void>(); // an HTML error page is not a picture
        return null;
      }
      final sink = tmp.openWrite();
      var n = 0;
      var tooBig = false;
      await for (final chunk in resp.stream) {
        n += chunk.length;
        if (n > (12 << 20)) {
          tooBig = true;
          break;
        }
        sink.add(chunk);
      }
      await sink.close();
      if (tooBig || n < 32) {
        if (tmp.existsSync()) tmp.deleteSync();
        return null;
      }
      await tmp.rename(f.path);
      return f;
    } catch (_) {
      try {
        if (tmp.existsSync()) tmp.deleteSync();
      } catch (_) {}
      return null;
    }
  }

  static Future<void> delete(String url) async {
    final p = _path;
    if (p == null) return;
    try {
      final f = File('$p/${_name(url)}');
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// Bytes and number of pictures stored on disk (both caches).
  static Future<(int bytes, int files)> usage() async {
    await init();
    var bytes = 0, files = 0;
    final dirs = <String>[];
    if (_path != null) dirs.add(_path!);
    try {
      final t = await getTemporaryDirectory();
      dirs.add('${t.path}/darkstoreImages');
    } catch (_) {}
    for (final path in dirs) {
      final d = Directory(path);
      if (!d.existsSync()) continue;
      try {
        await for (final e in d.list(recursive: true, followLinks: false)) {
          if (e is File) {
            files++;
            bytes += await e.length();
          }
        }
      } catch (_) {}
    }
    return (bytes, files);
  }

  static Future<void> clear() async {
    await init();
    final p = _path;
    if (p != null) {
      try {
        final d = Directory(p);
        if (d.existsSync()) {
          await for (final e in d.list()) {
            try {
              await e.delete(recursive: true);
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    try {
      await imageCacheManager.emptyCache();
    } catch (_) {}
  }

  /// Oldest pictures go first when the folder is over its limit, and anything
  /// not touched for 60 days.
  static Future<void> trim() async {
    final p = _path;
    if (p == null) return;
    try {
      final items = <(File, int, DateTime)>[];
      var total = 0;
      await for (final e in Directory(p).list(followLinks: false)) {
        if (e is! File) continue;
        final st = await e.stat();
        items.add((e, st.size, st.modified));
        total += st.size;
      }
      final now = DateTime.now();
      final needTrim = total > _maxBytes;
      items.sort((a, b) => a.$3.compareTo(b.$3));
      for (final it in items) {
        final old = now.difference(it.$3) > _maxAge;
        final over = needTrim && total > _keepBytes;
        if (!old && !over) continue;
        try {
          await it.$1.delete();
          total -= it.$2;
        } catch (_) {}
      }
    } catch (_) {}
  }
}

/// A picture request that can be withdrawn (the widget scrolled away).
class ImageRequest {
  final Future<File?> future;
  final void Function() cancel;
  const ImageRequest(this.future, this.cancel);
}

class _Job {
  final String key, u;
  final int px;
  final Completer<File?> done = Completer<File?>();
  int refs = 0;
  bool started = false;
  _Job(this.key, this.u, this.px);
}

/// Image handling the way Orion Store does it (Coil under the hood there):
///  * icons are ALWAYS requested as a 256 px proxy image (one cache entry per
///    picture whatever size it is drawn at); screenshots 720 px; big art 1280 px
///  * stage 1: the small proxy image, stage 2: the original link (+ mirrors),
///    then a coloured monogram; a picture that failed both is remembered
///  * at most 8 downloads run at once, the NEWEST request first (what is on
///    screen now), and a request whose widget has scrolled away before its turn
///    is dropped: fast flings never queue up pictures nobody can see
///  * nothing is downloaded in the background
class ImageHub {
  ImageHub._();
  static final Map<String, File> _ready = {};
  static final Map<String, _Job> _jobs = {};
  static final List<_Job> _queue = [];
  static int _active = 0;
  static const int _maxActive = 8;

  /// Memo maps are an optimisation, not storage. Bound them so browsing a big
  /// catalogue cannot pin thousands of entries for the whole session.
  static const int _maxMemo = 4000;
  static void _trimMemo() {
    if (_ready.length > _maxMemo) _ready.clear();
    if (dead.length > _maxMemo) dead.clear();
  }

  /// Images whose proxy and direct fetch both failed this session.
  static final Set<String> dead = {};

  static int bucket(int px) => px <= 256 ? 256 : (px <= 720 ? 720 : 1280);

  static String _key(String u, int px) => '$u|${bucket(px)}';

  /// Addresses to try, best first: small proxy image, then the original.
  static List<String> candidates(String u, int px) {
    final out = <String>[];
    void add(String s) {
      if (s.isNotEmpty && !out.contains(s)) out.add(s);
    }

    if (!isNetworkImageUrl(u)) return out;
    final b = bucket(px);
    if (imageHostOf(u) != 'wsrv.nl') {
      add(b == 256
          ? optimizedImageUrl(u, width: 256, height: 256)
          : optimizedImageUrl(u, height: b));
    }
    rawMirrors(u).forEach(add);
    if (u.startsWith('http://')) add('https://${u.substring(7)}');
    return out;
  }

  /// File already on this phone (memory index or disk), else null. Synchronous
  /// and cheap, so a cached picture is in the very first frame.
  static File? peek(String raw, int px) {
    final u = normalizeImageUrl(raw);
    final key = _key(u, px);
    final hit = _ready[key];
    if (hit != null) return hit;
    if (!ImageDisk.ready || !isNetworkImageUrl(u)) return null;
    for (final c in candidates(u, px)) {
      final f = ImageDisk.peek(c);
      if (f != null) {
        _ready[key] = f;
        _trimMemo();
        return f;
      }
    }
    return null;
  }

  static bool isDead(String raw, int px) =>
      dead.contains(_key(normalizeImageUrl(raw), px));

  /// Request with cancel (used by [SmartImage]).
  static ImageRequest request(String raw, {int px = 256}) {
    final u = normalizeImageUrl(raw);
    if (!isNetworkImageUrl(u)) {
      return ImageRequest(Future<File?>.value(null), () {});
    }
    final key = _key(u, px);
    final hit = _ready[key];
    if (hit != null) return ImageRequest(Future<File?>.value(hit), () {});
    if (dead.contains(key)) return ImageRequest(Future<File?>.value(null), () {});
    var job = _jobs[key];
    if (job == null) {
      job = _Job(key, u, px);
      _jobs[key] = job;
      _queue.add(job);
      _pump();
    }
    job.refs++;
    final j = job;
    var cancelled = false;
    return ImageRequest(j.done.future, () {
      if (cancelled) return;
      cancelled = true;
      j.refs--;
      if (j.refs <= 0 && !j.started) {
        _queue.remove(j);
        _jobs.remove(j.key);
        if (!j.done.isCompleted) j.done.complete(null);
      }
    });
  }

  /// Fire-and-wait version (no cancel): screenshots prefetch, colour lookup.
  static Future<File?> fetch(String raw, {int px = 256}) =>
      request(raw, px: px).future;

  static void _pump() {
    while (_active < _maxActive && _queue.isNotEmpty) {
      final job = _queue.removeLast(); // newest first = what is visible now
      job.started = true;
      _active++;
      _run(job).whenComplete(() {
        _active--;
        _jobs.remove(job.key);
        _pump();
      });
    }
  }

  static Future<void> _run(_Job job) async {
    File? result;
    try {
      await ImageDisk.init();
      final cands = candidates(job.u, job.px);
      for (final c in cands) {
        final f = ImageDisk.peek(c);
        if (f != null) {
          result = f;
          break;
        }
      }
      if (result == null) {
        for (final c in cands) {
          result = await ImageDisk.download(c);
          if (result != null) break;
        }
      }
    } catch (_) {}
    if (result != null) {
      _ready[job.key] = result;
    } else {
      dead.add(job.key);
    }
    _trimMemo();
    if (!job.done.isCompleted) job.done.complete(result);
  }

  /// A cached file turned out not to be a picture: drop it everywhere.
  static Future<void> reject(String raw, int px) async {
    final u = normalizeImageUrl(raw);
    _ready.remove(_key(u, px));
    for (final c in candidates(u, px)) {
      await ImageDisk.delete(c);
    }
  }

  /// Settings > "Clear image cache".
  static Future<void> clearAll() async {
    _ready.clear();
    dead.clear();
    await ImageDisk.clear();
  }

  /// Manual "tap to retry".
  static void forget(String raw, int px) {
    dead.remove(_key(normalizeImageUrl(raw), px));
  }

  /// Orion's `prefetchShots`: an opened app page's later screenshots, two at a
  /// time (the newest-first queue keeps visible icons ahead of them).
  static void prefetchShots(Iterable<String> urls) {
    final list = urls.where((u) => u.isNotEmpty).toList();
    var next = 0;
    Future<void> worker() async {
      while (next < list.length) {
        await fetch(list[next++], px: 720);
      }
    }

    worker();
    worker();
  }
}

/// Kept so older callers still compile. Orion does not preload icons while the
/// catalogue loads, so neither do we: this does nothing.
class ImageWarmer {
  ImageWarmer._();
  static void warm(Iterable<String> urls, {int max = 60}) {}
}
