import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../theme/palette.dart';

/// The backend refuses files above this (`MAX_APK_SIZE_MB`, default 200).
const int kMaxApkMb = 200;

/// Direct-APK link rules, the same ones the security backend applies when it downloads
/// the file (`app/services/downloader.py`): https only, no credentials, a public host,
/// the link must open the FILE (not a web page), the file must be a ZIP/APK and not
/// bigger than the cap. Checking here first means fewer "SCAN_FAILED: bad link" results.
class ApkLink {
  ApkLink._();

  static final RegExp _driveId =
      RegExp(r'/file/d/([A-Za-z0-9_-]{10,})|[?&]id=([A-Za-z0-9_-]{10,})');

  /// Sites that only offer a web page for the download.
  static const Map<String, String> _pageHosts = {
    'mediafire.com': 'MediaFire',
    'apkpure.com': 'APKPure',
    'apkmirror.com': 'APKMirror',
    'uptodown.com': 'Uptodown',
    'apkcombo.com': 'APKCombo',
    'play.google.com': 'Google Play',
    'mega.nz': 'MEGA',
    'mega.io': 'MEGA',
    'adf.ly': 'a link shortener with ads',
    'linkvertise.com': 'Linkvertise',
    't.me': 'Telegram',
    'facebook.com': 'Facebook',
  };

  /// Turns well-known "share" links into direct-download links (same as the backend).
  static String normalize(String raw) {
    final url = raw.trim();
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return url;
    final host = u.host.toLowerCase();
    if (host == 'drive.google.com' || host == 'docs.google.com') {
      final m = _driveId.firstMatch(url);
      final id = m == null ? null : (m.group(1) ?? m.group(2));
      if (id != null) {
        return 'https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t';
      }
    }
    if (host.endsWith('dropbox.com')) {
      return u.replace(queryParameters: {...u.queryParameters, 'dl': '1'}).toString();
    }
    if (host == 'github.com' && u.path.contains('/blob/')) {
      return u.replace(path: u.path.replaceFirst('/blob/', '/raw/')).toString();
    }
    return url;
  }

  /// null = fine. Otherwise a sentence the developer can act on.
  static String? validate(String raw) {
    final url = raw.trim();
    if (url.isEmpty) return null;
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty || !(u.scheme == 'http' || u.scheme == 'https')) {
      return 'This is not a valid web address. It must start with https://';
    }
    if (u.scheme != 'https') return 'The APK link must use https:// (http links are refused).';
    if (u.userInfo.isNotEmpty) return 'The link must not contain a user name or password.';
    final host = u.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.local') || host.endsWith('.internal')) {
      return 'This points to a private address. Use a public link.';
    }
    final ip = InternetAddress.tryParse(host);
    if (ip != null &&
        (ip.isLoopback ||
            ip.isLinkLocal ||
            ip.isMulticast ||
            _isPrivateV4(ip))) {
      return 'This points to a private address. Use a public link.';
    }
    for (final e in _pageHosts.entries) {
      if (host == e.key || host.endsWith('.${e.key}')) {
        return '${e.value} gives a web page, not the APK file. Upload the APK to '
            'GitHub Releases, Google Drive or Dropbox and share that link instead.';
      }
    }
    if ((host == 'drive.google.com' || host == 'docs.google.com') &&
        (u.path.contains('/folders/') || u.path.contains('/drive/folders'))) {
      return 'This is a Google Drive FOLDER. Share the APK file itself ("Anyone with the link").';
    }
    return null;
  }

  static bool _isPrivateV4(InternetAddress ip) {
    if (ip.type != InternetAddressType.IPv4) return false;
    final b = ip.rawAddress;
    return b[0] == 10 ||
        (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
        (b[0] == 192 && b[1] == 168) ||
        (b[0] == 100 && b[1] >= 64 && b[1] <= 127) ||
        b[0] == 0;
  }

  /// Opens the link like the backend will (first bytes only) and checks the result.
  static Future<ApkProbe> probe(String raw) async {
    final issue = validate(raw);
    if (issue != null) return ApkProbe.bad(issue);
    final url = normalize(raw);
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..followRedirects = true
        ..maxRedirects = 6
        ..headers.addAll({
          'Range': 'bytes=0-3',
          'User-Agent': 'DarkStoreLinkCheck/1.0',
          'Accept': '*/*',
          'Accept-Encoding': 'identity',
        });
      final res = await client.send(req).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200 && res.statusCode != 206) {
        await res.stream.drain<void>();
        return ApkProbe.bad(
            'The link did not work (HTTP ${res.statusCode}). Check that it is public.');
      }
      final ctype = (res.headers['content-type'] ?? '').toLowerCase();
      if (ctype.contains('text/html')) {
        await res.stream.drain<void>();
        return ApkProbe.bad('The link opens a web page, not a direct APK download.');
      }
      int? total;
      final cr = res.headers['content-range'];
      if (res.statusCode == 206 && cr != null && cr.contains('/')) {
        total = int.tryParse(cr.split('/').last.trim());
      } else {
        total = res.contentLength;
      }
      // read just the first bytes, then stop (the rest is never downloaded)
      final first = <int>[];
      await for (final chunk in res.stream.timeout(const Duration(seconds: 20))) {
        first.addAll(chunk);
        if (first.length >= 4) break;
      }
      if (first.length < 4) return ApkProbe.bad('The download was empty.');
      if (!(first[0] == 0x50 && first[1] == 0x4B && first[2] == 3 && first[3] == 4)) {
        return ApkProbe.bad('The file is not an APK (it is not a ZIP archive).');
      }
      if (total != null && total > kMaxApkMb * 1024 * 1024) {
        return ApkProbe.bad(
            'The file is larger than the allowed $kMaxApkMb MB (${(total / 1048576).toStringAsFixed(0)} MB).');
      }
      return ApkProbe.good(total, Uri.parse(url).host);
    } on TimeoutException {
      return ApkProbe.bad('The server did not answer in time.');
    } on SocketException {
      return ApkProbe.bad('Could not reach the server. Check the link and your connection.');
    } on http.ClientException {
      return ApkProbe.bad('Could not open the link.');
    } catch (_) {
      return ApkProbe.bad('Could not check the link.');
    } finally {
      client.close();
    }
  }
}

class ApkProbe {
  final bool ok;
  final String message;
  final int? bytes;
  final String host;
  const ApkProbe._(this.ok, this.message, this.bytes, this.host);
  factory ApkProbe.good(int? bytes, String host) => ApkProbe._(true, '', bytes, host);
  factory ApkProbe.bad(String message) => ApkProbe._(false, message, null, '');
  double? get mb => bytes == null ? null : bytes! / 1048576;
}

enum _Check { idle, checking, ok, bad }

/// Live link feedback under the APK field: rule check while typing (quiet, instant),
/// "direct link" conversion preview, and a "Check link" button that really opens it.
class ApkLinkPanel extends StatefulWidget {
  final TextEditingController controller;

  /// Called with the real size (MB) after a successful check.
  final void Function(double mb)? onSizeMb;
  const ApkLinkPanel({super.key, required this.controller, this.onSizeMb});

  @override
  State<ApkLinkPanel> createState() => _ApkLinkPanelState();
}

class _ApkLinkPanelState extends State<ApkLinkPanel> {
  Timer? _debounce;
  String _text = '';
  _Check _st = _Check.idle;
  ApkProbe? _probe;

  @override
  void initState() {
    super.initState();
    _text = widget.controller.text;
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      if (widget.controller.text != _text) {
        setState(() {
          _text = widget.controller.text;
          _st = _Check.idle;
          _probe = null;
        });
      }
    });
  }

  Future<void> _check() async {
    setState(() => _st = _Check.checking);
    final p = await ApkLink.probe(_text);
    if (!mounted) return;
    setState(() {
      _probe = p;
      _st = p.ok ? _Check.ok : _Check.bad;
    });
    if (p.ok && p.mb != null) widget.onSizeMb?.call(p.mb!);
  }

  Widget _box(Color c, IconData i, Widget child, {Key? key}) => Container(
        key: key,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: c.withOpacity(.10), borderRadius: BorderRadius.circular(14)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 20, color: c),
          const SizedBox(width: 10),
          Expanded(child: child),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final raw = _text.trim();
    Widget body;
    if (raw.isEmpty) {
      body = const SizedBox(key: ValueKey('empty'), width: double.infinity);
    } else {
      final issue = ApkLink.validate(raw);
      if (issue != null) {
        body = _box(const Color(0xFFEF4444), Icons.link_off_rounded,
            Text(issue, style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.35)),
            key: const ValueKey('issue'));
      } else {
        final direct = ApkLink.normalize(raw);
        final converted = direct != raw;
        body = Column(
          key: ValueKey('ok-${_st.name}'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_st == _Check.ok && _probe != null)
              _box(
                const Color(0xFF22C55E),
                Icons.verified_rounded,
                Text(
                    'Direct APK link${_probe!.mb != null ? ' · ${_probe!.mb!.toStringAsFixed(1)} MB' : ''} · ${_probe!.host}',
                    style: TextStyle(color: Pal.ink, fontWeight: FontWeight.w700, fontSize: 13)),
              )
            else if (_st == _Check.bad && _probe != null)
              _box(const Color(0xFFEF4444), Icons.error_outline_rounded,
                  Text(_probe!.message, style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.35)))
            else
              _box(
                Pal.accent,
                Icons.link_rounded,
                Text(
                    converted
                        ? 'This share link will be turned into a direct download link automatically.'
                        : 'The link looks fine. Check it to be sure it opens the APK itself.',
                    style: TextStyle(color: Pal.ink, fontSize: 13, height: 1.35)),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _st == _Check.checking ? null : _check,
                  icon: _st == _Check.checking
                      ? const SizedBox(
                          width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_st == _Check.ok ? Icons.refresh_rounded : Icons.travel_explore_rounded, size: 18),
                  label: Text(_st == _Check.checking
                      ? 'Opening the link…'
                      : (_st == _Check.idle ? 'Check link' : 'Check again')),
                ),
              ),
            ),
          ],
        );
      }
    }
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: body),
    );
  }
}
