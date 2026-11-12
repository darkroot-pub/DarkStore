import 'package:flutter/material.dart';
import '../../../../widgets/link_text.dart';
import '../../../../widgets/net_image.dart';

/// Full-screen photo pager for a chat: swipe between every photo of the conversation,
/// pinch / double-tap to zoom, copy the link or open it in the browser.
Future<void> showChatImageViewer(BuildContext context, List<String> urls, int initial) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, __, ___) => _Viewer(urls: urls, initial: initial.clamp(0, urls.length - 1)),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _Viewer extends StatefulWidget {
  final List<String> urls;
  final int initial;
  const _Viewer({required this.urls, required this.initial});
  @override
  State<_Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<_Viewer> {
  late final PageController _pc = PageController(initialPage: widget.initial);
  late int _i = widget.initial;
  bool _zoomed = false;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.urls[_i];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: _pc,
          physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => _ZoomPage(widget.urls[i], onZoom: (z) {
            if (z != _zoomed) setState(() => _zoomed = z);
          }),
        ),
        SafeArea(
          child: Row(children: [
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
            Expanded(child: Text(widget.urls.length > 1 ? '${_i + 1} / ${widget.urls.length}' : '', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70))),
            IconButton(tooltip: 'Copy link', icon: const Icon(Icons.link, color: Colors.white), onPressed: () => copyLink(context, url)),
            IconButton(tooltip: 'Open in browser', icon: const Icon(Icons.open_in_new, color: Colors.white), onPressed: () => openLink(context, url)),
          ]),
        ),
      ]),
    );
  }
}

class _ZoomPage extends StatefulWidget {
  final String url;
  final void Function(bool zoomed) onZoom;
  const _ZoomPage(this.url, {required this.onZoom});
  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _tc = TransformationController();
  Offset _tap = Offset.zero;

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _toggle() {
    final zoomedIn = _tc.value.getMaxScaleOnAxis() > 1.05;
    if (zoomedIn) {
      _tc.value = Matrix4.identity();
    } else {
      _tc.value = Matrix4.identity()
        ..translate(-_tap.dx * 1.5, -_tap.dy * 1.5)
        ..scale(2.5);
    }
    widget.onZoom(!zoomedIn);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _toggle,
      child: InteractiveViewer(
        transformationController: _tc,
        minScale: 1,
        maxScale: 5,
        onInteractionEnd: (_) => widget.onZoom(_tc.value.getMaxScaleOnAxis() > 1.05),
        child: Center(child: NetImage(widget.url, fit: BoxFit.contain)),
      ),
    );
  }
}
