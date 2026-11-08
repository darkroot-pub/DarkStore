import 'dart:convert';
import 'package:dio/dio.dart';
import 'google_drive.dart';

class LinkException implements Exception {
  final String message;
  const LinkException(this.message);
  @override
  String toString() => message;
}

/// Turns almost any "download link" into the real APK file URL, so installs and updates never
/// bounce the user to a browser:
///   Google Drive (any share link, big files too) · GitHub release page / latest / tag / download / blob
///   · api.github.com release · Dropbox · MediaFire · any page that links to an .apk · direct links.
class LinkResolver {
  static const _ua = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static Future<String> resolve(Dio dio, String raw, {CancelToken? cancel}) async {
    final url = raw.trim();
    if (url.isEmpty) throw const LinkException('No download link is set.');
    final u = Uri.tryParse(url);
    if (u == null || !u.hasScheme || u.host.isEmpty) throw const LinkException('This download link is not valid.');
    final host = u.host.toLowerCase();
    try {
      if (GoogleDrive.isDriveUrl(url)) return await GoogleDrive.resolve(dio, url, cancel: cancel);
      if (host == 'github.com' || host == 'www.github.com') return await _github(dio, u, cancel);
      if (host == 'api.github.com') return await _githubApi(dio, url, cancel);
      if (host.endsWith('dropbox.com')) return u.replace(queryParameters: {...u.queryParameters, 'dl': '1'}).toString();
      if (host.endsWith('mediafire.com')) return await _mediafire(dio, url, cancel);
      return await _generic(dio, url, cancel);
    } on DriveException catch (e) {
      throw LinkException(e.message);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw LinkException('Could not reach the download server (${e.type.name}). Check your internet and try again.');
    }
  }

  // ---------- GitHub ----------
  static Future<String> _github(Dio dio, Uri u, CancelToken? c) async {
    final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
    if (seg.length < 2) throw const LinkException('This GitHub link is not a release or file link.');
    final o = seg[0], r = seg[1], rest = seg.sublist(2);
    if (rest.length >= 2 && rest[0] == 'releases' && rest[1] == 'download') return u.toString(); // direct asset
    if (rest.length >= 3 && rest[0] == 'releases' && rest[1] == 'latest' && rest[2] == 'download') return u.toString();
    if (rest.isNotEmpty && (rest[0] == 'raw' || rest[0] == 'archive')) return u.toString();
    if (rest.isNotEmpty && rest[0] == 'blob') return u.replace(pathSegments: [o, r, 'raw', ...rest.sublist(1)]).toString();
    if (rest.isNotEmpty && rest[0] == 'actions') {
      throw const LinkException('GitHub Actions artifacts need a login. Attach the APK to a GitHub Release instead.');
    }
    final api = (rest.length >= 3 && rest[0] == 'releases' && rest[1] == 'tag')
        ? 'https://api.github.com/repos/$o/$r/releases/tags/${rest.sublist(2).join('/')}'
        : 'https://api.github.com/repos/$o/$r/releases/latest'; // repo page, /releases, /releases/latest
    return _githubApi(dio, api, c, list: 'https://api.github.com/repos/$o/$r/releases?per_page=8');
  }

  static Future<String> _githubApi(Dio dio, String api, CancelToken? c, {String? list}) async {
    Future<Response<String>> get(String url) => dio.get<String>(url,
        cancelToken: c,
        options: Options(responseType: ResponseType.plain, validateStatus: (_) => true, headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'DarkStore'}));
    var r = await get(api);
    if (r.statusCode == 403 || r.statusCode == 429) {
      throw const LinkException('GitHub is limiting requests right now. Try again in a few minutes.');
    }
    if (r.statusCode == 404 && list != null) r = await get(list); // no "latest" (only pre-releases)
    if (r.statusCode != 200) throw LinkException('GitHub could not find that release (${r.statusCode}).');
    final data = jsonDecode(r.data ?? 'null');
    final releases = data is List ? data : [data];
    for (final rel in releases) {
      if (rel is! Map) continue;
      final pick = _pickApk((rel['assets'] as List?) ?? const []);
      if (pick != null) return pick;
    }
    throw const LinkException('No .apk file was found in that GitHub release. Attach the APK to the release.');
  }

  /// Best APK of a release: not "debug", prefer universal/release, then the biggest.
  static String? _pickApk(List assets) {
    Map? best;
    var bestScore = -1 << 30;
    for (final a in assets) {
      if (a is! Map) continue;
      final name = '${a['name']}'.toLowerCase();
      if (!name.endsWith('.apk')) continue;
      var s = ((a['size'] as num?) ?? 0).toInt() ~/ 1024;
      if (name.contains('debug')) s -= 1 << 28;
      if (name.contains('universal')) s += 1 << 24;
      if (name.contains('release')) s += 1 << 22;
      if (best == null || s > bestScore) {
        best = a;
        bestScore = s;
      }
    }
    return best == null ? null : '${best['browser_download_url']}';
  }

  // ---------- MediaFire ----------
  static Future<String> _mediafire(Dio dio, String url, CancelToken? c) async {
    final html = await _page(dio, url, c);
    final m = RegExp(r'https?://download\d*\.mediafire\.com/[^"\x27\s<>]+', caseSensitive: false).firstMatch(html);
    if (m == null) throw const LinkException('MediaFire did not give a download link for this file.');
    return m.group(0)!.replaceAll('&amp;', '&');
  }

  // ---------- anything else ----------
  /// A real file -> use the link as it is. A web page -> look for an .apk link inside it.
  static Future<String> _generic(Dio dio, String url, CancelToken? c) async {
    final probe = CancelToken();
    c?.whenCancel.then((_) => probe.cancel());
    final r = await dio.get<ResponseBody>(url,
        cancelToken: probe,
        options: Options(responseType: ResponseType.stream, followRedirects: true, validateStatus: (_) => true, headers: {'User-Agent': _ua, 'Range': 'bytes=0-0'}));
    final status = r.statusCode ?? 0;
    final ct = (r.headers.value('content-type') ?? '').toLowerCase();
    final cd = (r.headers.value('content-disposition') ?? '').toLowerCase();
    if (status >= 400 && status != 416) {
      probe.cancel();
      throw LinkException('The download link returned an error ($status).');
    }
    if (!(ct.contains('text/html') && !cd.contains('attachment'))) {
      probe.cancel();
      return url;
    }
    final bytes = <int>[];
    try {
      await for (final b in r.data!.stream) {
        bytes.addAll(b);
        if (bytes.length > 400000) break;
      }
    } catch (_) {}
    final html = utf8.decode(bytes, allowMalformed: true);
    final m = RegExp(r'''href\s*=\s*["']([^"']+\.apk(?:\?[^"']*)?)["']''', caseSensitive: false).firstMatch(html);
    if (m != null) return Uri.parse(url).resolve(m.group(1)!.replaceAll('&amp;', '&')).toString();
    throw const LinkException('That link opens a web page, not an APK file. Use a direct link, a Google Drive file or a GitHub release.');
  }

  static Future<String> _page(Dio dio, String url, CancelToken? c) async {
    final r = await dio.get<String>(url, cancelToken: c, options: Options(responseType: ResponseType.plain, validateStatus: (_) => true, headers: {'User-Agent': _ua}));
    return r.data ?? '';
  }
}
