import 'google_drive.dart';

/// Hosts that always serve images over https, so a plain `http://` link to
/// them is upgraded (Android also blocks some cleartext traffic).
const List<String> _httpsHosts = [
  'ibb.co',
  'imgbb.com',
  'imgur.com',
  'postimg.cc',
  'googleapis.com',
  'googleusercontent.com',
  'ggpht.com',
  'firebasestorage.app',
  'supabase.co',
  'githubusercontent.com',
  'wikimedia.org',
  'wikipedia.org',
  'gitlab.com',
  'github.com',
  'jsdelivr.net',
  'raw.githack.com',
  'fdroid.org',
  'f-droid.org',
  'izzysoft.de',
];

bool _hostIn(String host, List<String> list) {
  for (final h in list) {
    if (host == h || host.endsWith('.$h')) return true;
  }
  return false;
}

/// Host name of [url] in lower case ('' when it has none).
String imageHostOf(String url) => (Uri.tryParse(url)?.host ?? '').toLowerCase();

/// Cleans an image link so it loads the same way everywhere in the app.
///
/// Understands what people really paste into a "logo / screenshot" field:
///  * stray spaces, line breaks, quotes, `<…>` and markdown `![x](…)`
///  * protocol-relative links (`//host/a.png`) and links without a scheme
///  * `&amp;` copied from HTML
///  * Google Drive share links  -> real thumbnail link
///  * Dropbox share links       -> direct (`raw=1`)
///  * GitHub / GitLab "blob" pages -> the raw file
///  * imgur page links (`imgur.com/abc123`) -> `i.imgur.com/abc123.jpg`
///  * plain `http://` on known image hosts -> `https://`
String normalizeImageUrl(String raw) {
  final hit = _normCache[raw];
  if (hit != null) return hit;
  if (_normCache.length > 4000) _normCache.clear();
  return _normCache[raw] = _normalize(raw);
}

/// Called for every image on every build, so results are remembered.
final Map<String, String> _normCache = {};
final RegExp _reMd = RegExp(r'^!?\[[^\]]*\]\(([^)\s]+)[^)]*\)$');
final RegExp _reWs = RegExp(r'[\r\n\t]');
final RegExp _reBareHost = RegExp(r'^[\w-]+(\.[\w-]+)+/');
final RegExp _reImgurId = RegExp(r'^[A-Za-z0-9]{5,8}$');

String _normalize(String raw) {
  var u = raw.trim().replaceAll('\u200b', '').replaceAll(_reWs, '');
  if (u.isEmpty) return u;

  // markdown image  ![alt](url)   /   <url>   /   "url"
  final md = _reMd.firstMatch(u);
  if (md != null) u = md.group(1)!;
  if (u.startsWith('<') && u.endsWith('>') && u.length > 2) {
    u = u.substring(1, u.length - 1);
  }
  if (u.length > 1 &&
      ((u.startsWith('"') && u.endsWith('"')) ||
          (u.startsWith("'") && u.endsWith("'")))) {
    u = u.substring(1, u.length - 1);
  }
  u = u.trim().replaceAll('&amp;', '&');
  if (u.isEmpty) return u;

  if (u.startsWith('//')) u = 'https:$u';
  if (!u.contains('://') &&
      !u.startsWith('data:') &&
      !u.startsWith('file:') &&
      !u.startsWith('/') &&
      _reBareHost.hasMatch(u)) {
    u = 'https://$u'; // "i.ibb.co/x/logo.png"
  }

  final driveId = GoogleDrive.fileId(u);
  if (driveId != null) {
    return 'https://drive.google.com/thumbnail?id=$driveId&sz=w1200';
  }

  final uri = Uri.tryParse(u);
  final host = (uri?.host ?? '').toLowerCase();

  // Dropbox share link -> direct file
  if (uri != null && (host == 'www.dropbox.com' || host == 'dropbox.com')) {
    final q = Map<String, String>.of(uri.queryParameters)
      ..remove('dl')
      ..['raw'] = '1';
    u = uri.replace(scheme: 'https', queryParameters: q).toString();
  }

  // GitHub blob / raw page -> raw.githubusercontent.com
  if (uri != null && (host == 'github.com' || host == 'www.github.com')) {
    final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (seg.length >= 5 && (seg[2] == 'blob' || seg[2] == 'raw')) {
      u = 'https://raw.githubusercontent.com/${seg[0]}/${seg[1]}/'
          '${seg.sublist(3).join('/')}';
    }
  }

  // GitLab blob page -> raw file
  if (uri != null && host.endsWith('gitlab.com') && u.contains('/-/blob/')) {
    u = u.replaceFirst('/-/blob/', '/-/raw/');
  }

  // imgur page (no file extension) -> direct image
  if (uri != null && (host == 'imgur.com' || host == 'www.imgur.com')) {
    final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (seg.length == 1 &&
        !seg[0].contains('.') &&
        _reImgurId.hasMatch(seg[0])) {
      u = 'https://i.imgur.com/${seg[0]}.jpg';
    }
  }

  if (u.startsWith('http://')) {
    final h = Uri.tryParse(u)?.host.toLowerCase() ?? '';
    if (_hostIn(h, _httpsHosts)) u = 'https://${u.substring(7)}';
  }

  // Encode spaces / broken chars but keep already-encoded % sequences.
  if (u.contains(' ') || u.contains('|') || u.contains('"')) {
    u = Uri.encodeFull(u);
  }
  return u;
}

/// True when [u] (already normalised) can be fetched over the network.
bool isNetworkImageUrl(String u) =>
    u.startsWith('http://') || u.startsWith('https://');

/// Browser-like headers – some image hosts reject the default Dart agent.
/// Accept includes image/svg+xml so SVG icons (Wikimedia etc.) are served.
const Map<String, String> kImageHeaders = {
  'User-Agent':
      'Mozilla/5.0 (Linux; Android 13; DarkStore) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36',
  'Accept':
      'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8',
};
