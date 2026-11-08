import 'dart:convert';
import 'package:dio/dio.dart';

class DriveException implements Exception {
  final String message;
  const DriveException(this.message);
  @override
  String toString() => message;
}

/// Turns any Google Drive share link into a real file URL (ported from the Kotlin app's GoogleDriveHelper
/// and extended). Handles big files that show Google's "can't scan for viruses" page, quota and
/// private-file pages, and reads the real confirm form so it keeps working when Google changes tokens.
class GoogleDrive {
  static const _ua = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static bool isDriveUrl(String u) => RegExp(r'(drive|docs)\.google\.com|drive\.usercontent\.google\.com', caseSensitive: false).hasMatch(u);

  /// file/d/ID, open?id=ID, uc?id=ID, docs.google.com/uc?id=ID …  (folders have no file id).
  static String? fileId(String url) {
    if (!isDriveUrl(url) || url.contains('/folders/')) return null;
    final d = RegExp(r'/file/d/([\w-]+)').firstMatch(url) ?? RegExp(r'/d/([\w-]+)').firstMatch(url);
    if (d != null) return d.group(1);
    return RegExp(r'[?&]id=([\w-]+)').firstMatch(url)?.group(1);
  }

  static String directUrl(String id, [String confirm = 't']) =>
      'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=$confirm';

  /// Returns a URL that serves the file itself. Non-Drive links are returned unchanged.
  static Future<String> resolve(Dio dio, String url, {CancelToken? cancel}) async {
    final id = fileId(url);
    if (id == null) {
      if (isDriveUrl(url)) {
        throw const DriveException('This is a Google Drive folder or an unsupported link. Use a link to the APK file itself.');
      }
      return url;
    }
    var next = directUrl(id);
    for (var i = 0; i < 4; i++) {
      final probe = CancelToken();
      cancel?.whenCancel.then((_) => probe.cancel());
      final r = await dio.get<ResponseBody>(
        next,
        cancelToken: probe,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: true,
          validateStatus: (_) => true,
          headers: {'User-Agent': _ua, 'Range': 'bytes=0-0'},
        ),
      );
      final ct = (r.headers.value('content-type') ?? '').toLowerCase();
      final cd = (r.headers.value('content-disposition') ?? '').toLowerCase();
      final status = r.statusCode ?? 0;
      final isHtml = ct.contains('text/html') && !cd.contains('attachment');
      if (!isHtml && (status == 200 || status == 206)) {
        probe.cancel(); // headers are enough; the real download happens next
        return next;
      }
      final bytes = <int>[];
      try {
        await for (final c in r.data!.stream) {
          bytes.addAll(c);
          if (bytes.length > 400000) break;
        }
      } catch (_) {}
      final html = utf8.decode(bytes, allowMalformed: true);
      final low = html.toLowerCase();
      if (low.contains('too many users have viewed or downloaded') || low.contains('download quota')) {
        throw const DriveException('Google Drive has temporarily limited downloads of this file (too many downloads). Try again later.');
      }
      if (low.contains('you need access') || low.contains('request access') || low.contains('accounts.google.com/servicelogin') || status == 404) {
        throw const DriveException('This Google Drive file is private or missing. Set sharing to "Anyone with the link".');
      }
      final form = _confirmUrl(html);
      if (form == null) {
        throw const DriveException('Google Drive did not give a download link for this file. Check the sharing settings.');
      }
      next = form;
    }
    throw const DriveException('Google Drive kept asking for confirmation. Please try again.');
  }

  /// Builds the URL from Google's confirm form (action + hidden inputs); falls back to a bare confirm token.
  static String? _confirmUrl(String html) {
    final f = RegExp(r'<form[^>]*action="([^"]+)"[^>]*>([\s\S]*?)</form>', caseSensitive: false).firstMatch(html);
    if (f != null && f.group(1)!.contains('download')) {
      final params = <String, String>{};
      for (final m in RegExp(r'<input[^>]*>', caseSensitive: false).allMatches(f.group(2)!)) {
        final tag = m.group(0)!;
        final n = RegExp(r'name="([^"]*)"', caseSensitive: false).firstMatch(tag)?.group(1);
        final v = RegExp(r'value="([^"]*)"', caseSensitive: false).firstMatch(tag)?.group(1);
        if (n != null && v != null) params[n] = v.replaceAll('&amp;', '&');
      }
      final base = f.group(1)!.replaceAll('&amp;', '&');
      if (params.isNotEmpty) {
        final q = params.entries.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&');
        return base.contains('?') ? '$base&$q' : '$base?$q';
      }
    }
    final id = RegExp(r'name="id"\s+value="([^"]+)"', caseSensitive: false).firstMatch(html)?.group(1);
    final tok = RegExp(r'confirm=([^"&\s>]+)', caseSensitive: false).firstMatch(html)?.group(1) ??
        RegExp(r'name="confirm"\s+value="([^"]+)"', caseSensitive: false).firstMatch(html)?.group(1);
    final uuid = RegExp(r'uuid=([^"&\s>]+)', caseSensitive: false).firstMatch(html)?.group(1);
    if (id != null && tok != null) {
      return 'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=$tok${uuid != null ? '&uuid=$uuid' : ''}';
    }
    return null;
  }
}
