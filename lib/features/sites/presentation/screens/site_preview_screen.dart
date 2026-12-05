import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/ui_kit.dart';
import '../../data/site_model.dart';
import '../../data/site_repository.dart';
import '../widgets/site_widgets.dart';

/// Full-screen preview of a website inside DarkStore.
///
/// The page is untrusted, so the view is locked down: no bridge to the app (no JavaScript channels),
/// https only (links to http:, intent:, market: and other schemes are blocked), the address bar always
/// shows the host that is really on screen, and cookies / storage are cleared when the preview closes.
class SitePreviewScreen extends ConsumerStatefulWidget {
  final String siteId;
  final SiteModel? initial;
  const SitePreviewScreen({super.key, required this.siteId, this.initial});
  @override
  ConsumerState<SitePreviewScreen> createState() => _SitePreviewScreenState();
}

class _SitePreviewScreenState extends ConsumerState<SitePreviewScreen> {
  @override
  Widget build(BuildContext context) =>
      SiteGate(id: widget.siteId, initial: widget.initial, builder: (s) => _Preview(site: s));
}

class _Preview extends ConsumerStatefulWidget {
  final SiteModel site;
  const _Preview({required this.site});
  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  late final WebViewController _c;
  int _progress = 0;
  String _host = '';
  bool _failed = false;
  bool _canBack = false;
  bool _canForward = false;
  bool _note = true;

  @override
  void initState() {
    super.initState();
    _host = widget.site.host;
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (req) {
          final u = Uri.tryParse(req.url);
          if (u != null && u.scheme == 'https') return NavigationDecision.navigate;
          if (req.url == 'about:blank') return NavigationDecision.navigate;
          if (req.isMainFrame && mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Blocked a link that is not a secure website.')));
          }
          return NavigationDecision.prevent;
        },
        onPageStarted: (url) {
          if (!mounted) return;
          setState(() {
            _failed = false;
            final h = Uri.tryParse(url)?.host ?? '';
            if (h.isNotEmpty) _host = h.startsWith('www.') ? h.substring(4) : h;
          });
        },
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onPageFinished: (_) => _refreshNav(),
        onWebResourceError: (e) {
          if (e.isForMainFrame == true && mounted) setState(() => _failed = true);
        },
      ))
      ..loadRequest(Uri.parse(widget.site.url));
    SiteRepository.countOpen(widget.site.id);
  }

  Future<void> _refreshNav() async {
    final b = await _c.canGoBack();
    final f = await _c.canGoForward();
    if (mounted) setState(() {
      _canBack = b;
      _canForward = f;
    });
  }

  @override
  void dispose() {
    // Leave nothing of the visited site on the phone.
    () async {
      try {
        await _c.clearCache();
        await _c.clearLocalStorage();
        await WebViewCookieManager().clearCookies();
      } catch (_) {}
    }();
    super.dispose();
  }

  Future<void> _external() async {
    final u = Uri.tryParse(widget.site.url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_canBack,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && _canBack) {
          await _c.goBack();
          _refreshNav();
        }
      },
      child: Scaffold(
        backgroundColor: Pal.surface,
        body: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(
                tooltip: 'Close preview',
                icon: Icon(Icons.close_rounded, color: Pal.ink),
                onPressed: () => context.canPop() ? context.pop() : context.go('/sites'),
              ),
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                  decoration: BoxDecoration(color: Pal.field, borderRadius: Rd.chip),
                  child: Row(children: [
                    Icon(Icons.lock_outline_rounded, size: 15, color: Pal.success),
                    const SizedBox(width: 6),
                    Expanded(child: Text(_host, maxLines: 1, overflow: TextOverflow.ellipsis, style: Ty.small.copyWith(fontWeight: FontWeight.w700))),
                  ]),
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: Icon(Icons.refresh_rounded, color: Pal.ink),
                onPressed: () {
                  setState(() => _failed = false);
                  _c.reload();
                },
              ),
              IconButton(
                tooltip: 'Open in browser',
                icon: Icon(Icons.open_in_new_rounded, color: Pal.ink),
                onPressed: _external,
              ),
            ]),
            SizedBox(
              height: 2,
              child: _progress < 100 && !_failed ? LinearProgressIndicator(value: _progress / 100, minHeight: 2) : null,
            ),
            if (_note)
              Container(
                color: Pal.field,
                padding: const EdgeInsets.fromLTRB(Sp.lg, 6, 4, 6),
                child: Row(children: [
                  Expanded(
                    child: Text('Preview. DarkStore does not control this website.', style: Ty.caption.copyWith(color: Pal.sub)),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Hide note',
                    icon: Icon(Icons.close_rounded, size: 16, color: Pal.sub),
                    onPressed: () => setState(() => _note = false),
                  ),
                ]),
              ),
            Expanded(
              child: _failed
                  ? DsEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'This website did not open',
                      message: 'It may be offline, or it does not allow previews. You can still open it in your browser.',
                      actionLabel: 'Open in browser',
                      actionIcon: Icons.open_in_new_rounded,
                      onAction: _external,
                    )
                  : WebViewWidget(controller: _c),
            ),
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                    color: Pal.ink,
                    onPressed: _canBack
                        ? () async {
                            await _c.goBack();
                            _refreshNav();
                          }
                        : null,
                  ),
                  IconButton(
                    tooltip: 'Forward',
                    icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
                    color: Pal.ink,
                    onPressed: _canForward
                        ? () async {
                            await _c.goForward();
                            _refreshNav();
                          }
                        : null,
                  ),
                ]),
                SiteLikeButton(site: widget.site, large: true),
                IconButton(
                  tooltip: 'Report',
                  icon: Icon(Icons.flag_outlined, color: Pal.ink),
                  onPressed: () => showReportSiteSheet(context, ref, widget.site),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
