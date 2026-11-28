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
      return ApkProbe.bad('The server behind this link did not answer in time.', soft: true);
    } on SocketException {
      return ApkProbe.bad('Could not reach this link. Check the address and your connection.', soft: true);
    } on http.ClientException {
      return ApkProbe.bad('Could not open this link. Check the address and your connection.', soft: true);
    } catch (_) {
      return ApkProbe.bad('Could not check this link right now.', soft: true);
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

  /// The link could not be reached at all (no internet, timeout, DNS). That says nothing about the
  /// link itself, so the UI shows a calm "try again" note instead of a red "this link is wrong".
  final bool soft;
  const ApkProbe._(this.ok, this.message, this.bytes, this.host, this.soft);
  factory ApkProbe.good(int? bytes, String host) => ApkProbe._(true, '', bytes, host, false);
  factory ApkProbe.bad(String message, {bool soft = false}) => ApkProbe._(false, message, null, '', soft);
  double? get mb => bytes == null ? null : bytes! / 1048576;
}

/// What the panel is doing with the pasted link.
enum LinkCheckState { idle, checking, ok, bad, unreachable }

/// Opens a link and reports what it found. Replaceable so the panel can be tested without a network.
typedef ApkProber = Future<ApkProbe> Function(String raw);

/// Live link feedback under the APK field. There is no button: as soon as a link is pasted (or the
/// typing pauses) the panel opens it, reads only the first bytes and says whether it works, how big
/// the file is and which host serves it. It never talks to the DarkStore security server, so it keeps
/// working when that server is offline, and it never blocks submitting.
class ApkLinkPanel extends StatefulWidget {
  final TextEditingController controller;

  /// Called with the real size (MB) after a successful check.
  final void Function(double mb)? onSizeMb;

  /// Tells the owner how the check ended (for example to enable or disable a button).
  final ValueChanged<LinkCheckState>? onState;

  /// Test seam; defaults to the real [ApkLink.probe].
  final ApkProber? prober;
  const ApkLinkPanel({super.key, required this.controller, this.onSizeMb, this.onState, this.prober});

  @override
  State<ApkLinkPanel> createState() => _ApkLinkPanelState();
}

class _ApkLinkPanelState extends State<ApkLinkPanel> {
  static const _typingPause = Duration(milliseconds: 650);
  static const _pastePause = Duration(milliseconds: 120);

  Timer? _debounce;
  String _text = '';
  LinkCheckState _st = LinkCheckState.idle;
  ApkProbe? _probe;
  int _run = 0; // only the newest check may write its result

  ApkProber get _prober => widget.prober ?? ApkLink.probe;

  @override
  void initState() {
    super.initState();
    _text = widget.controller.text;
    widget.controller.addListener(_changed);
    if (_checkable(_text)) _schedule(_pastePause);
  }

  @override
  void didUpdateWidget(covariant ApkLinkPanel old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _run++;
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  static bool _checkable(String raw) => raw.trim().isNotEmpty && ApkLink.validate(raw) == null;

  void _set(LinkCheckState s, [ApkProbe? p]) {
    _st = s;
    _probe = p;
    widget.onState?.call(s);
  }

  void _changed() {
    final next = widget.controller.text;
    if (next.trim() == _text.trim()) return;
    final pasted = (next.length - _text.length).abs() > 8; // a paste lands in one go: no need to wait
    _debounce?.cancel();
    _run++;
    setState(() {
      _text = next;
      _set(_checkable(next) ? LinkCheckState.checking : LinkCheckState.idle);
    });
    if (_checkable(next)) _schedule(pasted ? _pastePause : _typingPause);
  }

  void _schedule(Duration wait) {
    _debounce?.cancel();
    _debounce = Timer(wait, () => unawaited(_check()));
  }

  Future<void> _check() async {
    final raw = _text;
    if (!_checkable(raw)) return;
    final run = ++_run;
    if (_st != LinkCheckState.checking) setState(() => _set(LinkCheckState.checking));
    ApkProbe p;
    try {
      p = await _prober(raw);
    } catch (_) {
      p = ApkProbe.bad('Could not check this link right now.', soft: true);
    }
    if (!mounted || run != _run) return; // the text changed while we were away
    setState(() => _set(p.ok ? LinkCheckState.ok : (p.soft ? LinkCheckState.unreachable : LinkCheckState.bad), p));
    if (p.ok && p.mb != null) widget.onSizeMb?.call(p.mb!);
  }

  Widget _box({
    required Key key,
    required Color tone,
    required Widget leading,
    required String title,
    String? detail,
    Widget? action,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = Pal.accentTextFor(tone, dark: dark, amoled: Pal.amoled);
    return Semantics(
      container: true,
      liveRegion: true,
      label: detail == null ? title : '$title. $detail',
      child: Container(
        key: key,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
        decoration: BoxDecoration(
          color: tone.withOpacity(.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tone.withOpacity(.28)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: leading),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13.5, height: 1.3)),
                if (detail != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail, style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.35)),
                  ),
              ]),
            ),
          ),
          if (action != null) action,
        ]),
      ),
    );
  }

  Widget _retry() => TextButton(
        onPressed: () => unawaited(_check()),
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        child: const Text('Try again'),
      );

  Widget _body() {
    final raw = _text.trim();
    if (raw.isEmpty) return const SizedBox(key: ValueKey('empty'), width: double.infinity);

    final issue = ApkLink.validate(raw);
    if (issue != null) {
      return _box(
        key: const ValueKey('issue'),
        tone: Pal.danger,
        leading: Icon(Icons.link_off_rounded, size: 20, color: Pal.danger),
        title: 'This link will not work',
        detail: issue,
      );
    }

    final converted = ApkLink.normalize(raw) != raw;
    final note = converted ? 'Share link converted to a direct download for you.' : null;
    switch (_st) {
      case LinkCheckState.ok:
        final p = _probe!;
        return _box(
          key: const ValueKey('ok'),
          tone: Pal.success,
          leading: Icon(Icons.check_circle_rounded, size: 20, color: Pal.success),
          title: 'Link works${p.mb != null ? ' · ${p.mb!.toStringAsFixed(1)} MB' : ''} · ${p.host}',
          detail: note ?? 'It opens the APK file directly.',
        );
      case LinkCheckState.bad:
        return _box(
          key: const ValueKey('bad'),
          tone: Pal.danger,
          leading: Icon(Icons.error_rounded, size: 20, color: Pal.danger),
          title: 'This link is not working',
          detail: _probe?.message,
          action: _retry(),
        );
      case LinkCheckState.unreachable:
        return _box(
          key: const ValueKey('unreachable'),
          tone: Pal.warning,
          leading: Icon(Icons.wifi_off_rounded, size: 20, color: Pal.warning),
          title: 'Could not check this link right now',
          detail: '${_probe?.message ?? ''} You can still submit; the scan will open it again.'.trim(),
          action: _retry(),
        );
      case LinkCheckState.idle:
      case LinkCheckState.checking:
        return _box(
          key: const ValueKey('checking'),
          tone: Pal.accent,
          leading: SizedBox(
            width: 20,
            height: 20,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: CircularProgressIndicator(strokeWidth: 2.4, color: Pal.accent),
            ),
          ),
          title: 'Checking your link…',
          detail: note ?? 'Opening it the way the scanner will. Only the first bytes are read.',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: _body()),
    );
  }
}
