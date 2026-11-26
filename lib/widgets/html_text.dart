import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/palette.dart';
import 'link_text.dart' show findLinks;

final RegExp _tagRe = RegExp(r'<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*?)(/?)>');

/// True when [s] contains something that looks like an HTML tag.
bool looksLikeHtml(String s) => _tagRe.hasMatch(s);

/// Removes tags and decodes entities (used for length checks / previews).
String stripHtml(String s) {
  if (!looksLikeHtml(s)) return s;
  return _decode(s.replaceAll(_tagRe, ' ')).replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

String _decode(String s) {
  var out = s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&mdash;', '—')
      .replaceAll('&ndash;', '–')
      .replaceAll('&hellip;', '…')
      .replaceAll('&copy;', '©');
  out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final c = int.tryParse(m.group(1)!);
    return c == null ? m.group(0)! : String.fromCharCode(c);
  });
  out = out.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (m) {
    final c = int.tryParse(m.group(1)!, radix: 16);
    return c == null ? m.group(0)! : String.fromCharCode(c);
  });
  return out.replaceAll('&amp;', '&');
}

/// Shows text that may contain simple HTML (<b>, <i>, <u>, <a>, <p>, <br>,
/// <ul>/<ol>/<li>, <h1>–<h6>, <code>, <blockquote>) as formatted text.
/// Plain text is shown as it is. Links open in the browser.
class HtmlText extends StatefulWidget {
  final String html;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  const HtmlText(
    this.html, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
  });

  @override
  State<HtmlText> createState() => _HtmlTextState();
}

class _HtmlTextState extends State<HtmlText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https' || uri.scheme == 'mailto')) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  /// Plain text with tappable links: http(s):// and www. addresses and
  /// e-mails are underlined and open on tap (like the Orion store).
  List<InlineSpan> _linkify(String text, TextStyle style) {
    final hits = findLinks(text).where((h) {
      final t = h.shown.toLowerCase();
      return t.startsWith('http') || t.startsWith('www.') || h.target.startsWith('mailto:');
    }).toList();
    if (hits.isEmpty) return [TextSpan(text: text, style: style)];
    final out = <InlineSpan>[];
    var pos = 0;
    for (final h in hits) {
      if (h.start < pos) continue;
      if (h.start > pos) {
        out.add(TextSpan(text: text.substring(pos, h.start), style: style));
      }
      final target = h.target;
      final rec = TapGestureRecognizer()..onTap = () => _open(target);
      _recognizers.add(rec);
      out.add(TextSpan(
        text: text.substring(h.start, h.end),
        style: style.merge(TextStyle(
            color: Pal.accentText, decoration: TextDecoration.underline)),
        recognizer: rec,
      ));
      pos = h.end;
    }
    if (pos < text.length) {
      out.add(TextSpan(text: text.substring(pos), style: style));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    _disposeRecognizers();
    final spans = looksLikeHtml(widget.html)
        ? _build(widget.html, base)
        : _linkify(widget.html, const TextStyle());
    return Text.rich(
      TextSpan(style: base, children: spans),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }

  List<InlineSpan> _build(String html, TextStyle base) {
    final spans = <InlineSpan>[];
    var bold = 0, italic = 0, underline = 0, code = 0, heading = 0;
    final links = <String>[];
    final lists = <_ListCtx>[];
    var lastWasBreak = true; // at the start nothing to separate from

    TextStyle current() {
      var s = const TextStyle();
      if (bold > 0 || heading > 0) s = s.merge(const TextStyle(fontWeight: FontWeight.w700));
      if (italic > 0) s = s.merge(const TextStyle(fontStyle: FontStyle.italic));
      if (underline > 0) s = s.merge(const TextStyle(decoration: TextDecoration.underline));
      if (code > 0) s = s.merge(const TextStyle(fontFamily: 'monospace'));
      if (heading > 0) s = s.merge(TextStyle(fontSize: (base.fontSize ?? 14) * 1.15, color: Pal.ink));
      if (links.isNotEmpty) {
        s = s.merge(TextStyle(color: Pal.accentText, decoration: TextDecoration.underline));
      }
      return s;
    }

    void addText(String raw) {
      if (raw.isEmpty) return;
      final t = _decode(raw);
      if (t.isEmpty) return;
      if (links.isNotEmpty) {
        final url = links.last;
        final rec = TapGestureRecognizer()..onTap = () => _open(url);
        _recognizers.add(rec);
        spans.add(TextSpan(text: t, style: current(), recognizer: rec));
      } else {
        // a bare address typed inside a paragraph is tappable too
        spans.addAll(_linkify(t, current()));
      }
      lastWasBreak = t.endsWith('\n');
    }

    void newline({bool blank = false}) {
      if (spans.isEmpty) return;
      final need = blank ? 2 : 1;
      // Count trailing newlines already emitted.
      var have = 0;
      for (var i = spans.length - 1; i >= 0 && have < need; i--) {
        final sp = spans[i];
        final text = sp is TextSpan ? (sp.text ?? '') : '';
        if (text.isEmpty) continue;
        var k = text.length - 1;
        while (k >= 0 && text[k] == '\n' && have < need) {
          have++;
          k--;
        }
        if (k >= 0) break;
      }
      if (have < need) spans.add(TextSpan(text: '\n' * (need - have)));
      lastWasBreak = true;
    }

    var pos = 0;
    for (final m in _tagRe.allMatches(html)) {
      var text = html.substring(pos, m.start);
      // HTML whitespace collapsing is skipped on purpose: F-Droid texts use
      // real newlines for paragraphs, so keep them (but trim stray blanks).
      if (lastWasBreak) text = text.replaceFirst(RegExp(r'^[ \t\n]+'), '');
      text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
      addText(text);
      pos = m.end;

      final closing = m.group(1) == '/';
      final name = m.group(2)!.toLowerCase();
      final attrs = m.group(3) ?? '';
      final selfClose = m.group(4) == '/';

      switch (name) {
        case 'b':
        case 'strong':
          bold += closing ? (bold > 0 ? -1 : 0) : 1;
          break;
        case 'i':
        case 'em':
        case 'cite':
          italic += closing ? (italic > 0 ? -1 : 0) : 1;
          break;
        case 'u':
          underline += closing ? (underline > 0 ? -1 : 0) : 1;
          break;
        case 'code':
        case 'tt':
        case 'pre':
          code += closing ? (code > 0 ? -1 : 0) : 1;
          if (name == 'pre') newline();
          break;
        case 'a':
          if (closing) {
            if (links.isNotEmpty) links.removeLast();
          } else {
            final h = RegExp(r'''href\s*=\s*["']([^"']*)["']''', caseSensitive: false)
                .firstMatch(attrs);
            links.add(_decode(h?.group(1) ?? ''));
          }
          break;
        case 'br':
          newline();
          break;
        case 'p':
        case 'div':
        case 'blockquote':
          newline(blank: closing || name == 'p');
          break;
        case 'h1':
        case 'h2':
        case 'h3':
        case 'h4':
        case 'h5':
        case 'h6':
          if (closing) {
            if (heading > 0) heading--;
            newline(blank: true);
          } else {
            newline(blank: true);
            heading++;
          }
          break;
        case 'ul':
        case 'ol':
          if (closing) {
            if (lists.isNotEmpty) lists.removeLast();
            newline(blank: lists.isEmpty);
          } else {
            newline();
            lists.add(_ListCtx(ordered: name == 'ol'));
          }
          break;
        case 'li':
          if (!closing && !selfClose) {
            newline();
            final ctx = lists.isNotEmpty ? lists.last : null;
            final depth = lists.isEmpty ? 0 : lists.length - 1;
            final marker = ctx != null && ctx.ordered ? '${++ctx.n}. ' : '• ';
            spans.add(TextSpan(text: '${'    ' * depth}$marker'));
            lastWasBreak = false;
          } else if (closing) {
            newline();
          }
          break;
        default:
          break; // unknown tag: ignore, keep its text
      }
    }
    var tail = html.substring(pos);
    if (lastWasBreak) tail = tail.replaceFirst(RegExp(r'^[ \t\n]+'), '');
    addText(tail.replaceAll(RegExp(r'\n{3,}'), '\n\n'));

    // Trim trailing newlines.
    while (spans.isNotEmpty) {
      final last = spans.last;
      if (last is TextSpan && (last.text ?? '').trim().isEmpty && last.recognizer == null) {
        spans.removeLast();
      } else {
        break;
      }
    }
    return spans;
  }
}

class _ListCtx {
  final bool ordered;
  int n = 0;
  _ListCtx({required this.ordered});
}
