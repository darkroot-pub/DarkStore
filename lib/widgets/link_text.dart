import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

final _linkRe = RegExp(
  r'(https?:\/\/[^\s<>"]+|www\.[^\s<>"]+|[\w.+-]+@[\w-]+(?:\.[\w-]+)+|\b[a-z0-9-]+\.(?:com|net|org|io|app|dev|xyz|me|co|in|np|info|cloud|store|ai)\b(?:\/[^\s<>"]*)?)',
  caseSensitive: false,
);

const _trail = '.,!?;:)]}\'"';

class _Hit {
  final int start, end;
  final String shown, target;
  _Hit(this.start, this.end, this.shown, this.target);
}

List<_Hit> findLinks(String text) {
  final out = <_Hit>[];
  for (final m in _linkRe.allMatches(text)) {
    var s = m.group(0)!;
    var end = m.end;
    while (s.isNotEmpty && _trail.contains(s[s.length - 1])) {
      s = s.substring(0, s.length - 1);
      end--;
    }
    if (s.length < 4) continue;
    final isMail = !s.contains('/') && s.contains('@');
    final target = isMail ? 'mailto:$s' : (s.toLowerCase().startsWith('http') ? s : 'https://$s');
    out.add(_Hit(m.start, end, s, target));
  }
  return out;
}

/// The URL when the whole message is one picture link (jpg/png/webp/gif… or a known image host).
String? imageLinkOf(String text) {
  final t = text.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  final hits = findLinks(t);
  if (hits.length != 1 || hits.first.shown != t) return null;
  final u = Uri.tryParse(hits.first.target);
  if (u == null || !u.scheme.startsWith('http')) return null;
  final path = u.path.toLowerCase();
  final host = u.host.toLowerCase();
  final ext = RegExp(r'\.(jpe?g|png|gif|webp|bmp)$').hasMatch(path);
  final hosted = host.endsWith('ibb.co') || host.endsWith('imgur.com') || host.endsWith('googleusercontent.com') || (host.contains('firebasestorage') && u.queryParameters['alt'] == 'media');
  return (ext || hosted) ? hits.first.target : null;
}

Future<void> openLink(BuildContext context, String target) async {
  final u = Uri.tryParse(target);
  if (u == null) return;
  final ok = await launchUrl(u, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Couldn't open this link.")));
  }
}

/// Text where links / e-mails / bare domains are underlined and tappable.
/// Tap = open, long-press = copy the link.
class LinkText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final Color linkColor;
  const LinkText(this.text, {super.key, required this.style, required this.linkColor});
  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  final _rec = <TapGestureRecognizer>[];

  void _free() {
    for (final r in _rec) {
      r.dispose();
    }
    _rec.clear();
  }

  @override
  void dispose() {
    _free();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _free();
    final t = widget.text;
    final hits = findLinks(t);
    if (hits.isEmpty) return Text(t, style: widget.style);
    final spans = <InlineSpan>[];
    var i = 0;
    for (final h in hits) {
      if (h.start > i) spans.add(TextSpan(text: t.substring(i, h.start)));
      final r = TapGestureRecognizer()..onTap = () => openLink(context, h.target);
      _rec.add(r);
      spans.add(TextSpan(
        text: h.shown,
        recognizer: r,
        style: TextStyle(color: widget.linkColor, decoration: TextDecoration.underline, decorationColor: widget.linkColor, fontWeight: FontWeight.w600),
      ));
      i = h.end;
    }
    if (i < t.length) spans.add(TextSpan(text: t.substring(i)));
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

Future<void> copyLink(BuildContext context, String link) async {
  await Clipboard.setData(ClipboardData(text: link));
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied')));
}
