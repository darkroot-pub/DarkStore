import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/palette.dart';

/// What a [LinkChip] points at; decides the icon.
enum LinkKind { website, github, source, release }

/// Turns whatever a developer typed ("example.com", "https://…", "octocat") into a
/// launchable https [Uri]. Returns null when it cannot be a web address.
Uri? normalizeLink(String raw, {bool githubHandle = false}) {
  var t = raw.trim();
  if (t.isEmpty) return null;
  if (githubHandle && !t.contains('/') && !t.contains('.')) {
    t = 'https://github.com/$t';
  } else if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(t)) {
    t = 'https://$t';
  }
  final u = Uri.tryParse(t);
  if (u == null || !(u.isScheme('http') || u.isScheme('https')) || u.host.isEmpty) {
    return null;
  }
  return u;
}

/// Short text for a link: `example.com`, or `github.com/owner` for GitHub.
String linkLabel(Uri u) {
  final host = u.host.startsWith('www.') ? u.host.substring(4) : u.host;
  if (host == 'github.com') {
    final seg = u.pathSegments.where((s) => s.isNotEmpty).take(2).join('/');
    return seg.isEmpty ? host : '$host/$seg';
  }
  return host;
}

const _githubMark =
    'M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0016 8c0-4.42-3.58-8-8-8z';

const _githubSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><path fill="#000" d="$_githubMark"/></svg>';

/// The brand mark for GitHub, tinted with [color].
class GithubIcon extends StatelessWidget {
  final double size;
  final Color color;
  const GithubIcon({super.key, required this.color, this.size = 18});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      _githubSvg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// A tappable link pill: round icon badge (globe for websites, the GitHub mark for
/// GitHub, code / open icons for source & release), the short address, and an
/// "opens outside" arrow. Replaces the old full-URL cards, action chips and text buttons.
class LinkChip extends StatelessWidget {
  final String url;
  final LinkKind? kind;

  /// Overrides the text; by default the short address of [url] is shown.
  final String? label;

  /// Treat a bare word like `octocat` as a GitHub username.
  final bool githubHandle;

  const LinkChip({
    super.key,
    required this.url,
    this.kind,
    this.label,
    this.githubHandle = false,
  });

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      messenger?.showSnackBar(SnackBar(content: Text('Could not open ${linkLabel(uri)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final uri = normalizeLink(url, githubHandle: githubHandle);
    if (uri == null) return const SizedBox.shrink();
    final k = kind ??
        (uri.host == 'github.com' || uri.host.endsWith('.github.com')
            ? LinkKind.github
            : LinkKind.website);
    final accent = Pal.accent;
    final sideBySide = _SideBySide.of(context);
    final text = label ?? linkLabel(uri);
    final Widget icon = switch (k) {
      LinkKind.github => GithubIcon(color: accent, size: 17),
      LinkKind.website => Icon(Icons.language_rounded, size: 19, color: accent),
      LinkKind.source => Icon(Icons.code_rounded, size: 19, color: accent),
      LinkKind.release => Icon(Icons.new_releases_outlined, size: 18, color: accent),
    };
    final title = switch (k) {
      LinkKind.github => 'GitHub',
      LinkKind.website => 'Website',
      LinkKind.source => 'Source code',
      LinkKind.release => 'Release page',
    };

    final badge = sideBySide ? 28.0 : 32.0;
    return Semantics(
      button: true,
      link: true,
      label: '$title, $text',
      excludeSemantics: true,
      onTap: () => _open(context, uri),
      child: Material(
        color: Pal.surface,
        shape: StadiumBorder(side: BorderSide(color: Pal.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context, uri),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48, maxWidth: sideBySide ? double.infinity : 300),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(8, 6, sideBySide ? 10 : 14, 6),
              child: Row(
                mainAxisSize: sideBySide ? MainAxisSize.max : MainAxisSize.min,
                children: [
                  Container(
                    width: badge,
                    height: badge,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withOpacity(Pal.dark ? 0.18 : 0.12),
                    ),
                    child: icon,
                  ),
                  SizedBox(width: sideBySide ? 8 : 10),
                  // Side by side the text takes the free width (and ellipsizes); alone it hugs its content.
                  Flexible(
                    fit: sideBySide ? FlexFit.tight : FlexFit.loose,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11,
                                height: 1.1,
                                color: Pal.mute,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: sideBySide ? 12.5 : 13.5,
                                height: 1.1,
                                color: Pal.ink,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  if (!sideBySide) ...[
                    const SizedBox(width: 8),
                    Icon(Icons.north_east_rounded, size: 15, color: Pal.mute),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the [LinkChip]s below that they share a row, so they use the compact layout.
class _SideBySide extends InheritedWidget {
  const _SideBySide({required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SideBySide>() != null;

  @override
  bool updateShouldNotify(_SideBySide old) => false;
}

/// Lays link chips out: two chips share one row (equal width, side by side); one or three
/// or more flow with a [Wrap] so they can go onto a second line.
class LinkChipRow extends StatelessWidget {
  final List<Widget> chips;
  final WrapAlignment alignment;
  const LinkChipRow({
    super.key,
    required this.chips,
    this.alignment = WrapAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();
    if (chips.length == 2) {
      return _SideBySide(
        child: Row(children: [
          Expanded(child: chips[0]),
          const SizedBox(width: 8),
          Expanded(child: chips[1]),
        ]),
      );
    }
    return Wrap(
      alignment: alignment,
      spacing: 8,
      runSpacing: 8,
      children: chips,
    );
  }
}
