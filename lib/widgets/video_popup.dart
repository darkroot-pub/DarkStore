import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/utils/video_utils.dart';
import '../theme/palette.dart';
import 'tappable.dart';

/// Origin / referrer the embedded player is told it lives on.
///
/// YouTube error **153** ("video player configuration error") is raised when
/// an embed is opened without a valid HTTP referrer, which is exactly what
/// a bare WebView does. Loading our own HTML with an https `baseUrl` and
/// passing the same value as `origin` makes the WebView send a proper
/// referrer, which is what the YouTube embedded-player policy requires.
const String kEmbedOrigin = 'https://darkrootstore.vercel.app';

/// Trailer shown **in place** (no popup): a thumbnail with a play button;
/// tapping it swaps the thumbnail for the player in the same 16:9 box.
///
/// * YouTube plays in the official IFrame player (controls untouched, never
///   covered, 16:9 box is far above YouTube's 200×200 minimum, playback only
///   starts after the user taps).
/// * Direct .mp4 / .webm links use the native player.
/// * If YouTube refuses the embed (100/101/150/153) the box explains why and
///   offers Retry / "Open in YouTube" – never an automatic redirect.
class InlineTrailer extends StatefulWidget {
  final String url;
  const InlineTrailer({super.key, required this.url});

  @override
  State<InlineTrailer> createState() => _InlineTrailerState();
}

class _InlineTrailerState extends State<InlineTrailer> {
  bool _playing = false;

  @override
  Widget build(BuildContext context) {
    final url = widget.url.trim();
    final ytId = youtubeIdFromUrl(url);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: _playing
            ? (ytId != null
                ? _YouTubePlayer(videoId: ytId, originalUrl: url)
                : _DirectPlayer(url: url, autoPlay: true))
            : Tappable(
              label: 'Play video',
                onTap: () => setState(() => _playing = true),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(color: Colors.black),
                    if (ytId != null)
                      Image.network(
                        youtubeThumb(ytId),
                        fit: BoxFit.cover,
                        cacheWidth: 720,
                        cacheHeight: 405,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      )
                    else
                      const Center(
                        child: Icon(Icons.ondemand_video,
                            color: Colors.white54, size: 48),
                      ),
                    Container(color: Colors.black26),
                    const Center(
                      child: Icon(Icons.play_circle_fill,
                          size: 72, color: Colors.white),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// YouTube (IFrame Player API inside a WebView)
// ---------------------------------------------------------------------------

class _YouTubePlayer extends StatefulWidget {
  final String videoId;
  final String originalUrl;
  const _YouTubePlayer({required this.videoId, required this.originalUrl});

  @override
  State<_YouTubePlayer> createState() => _YouTubePlayerState();
}

class _YouTubePlayerState extends State<_YouTubePlayer> {
  late final WebViewController _controller;
  Timer? _watchdog;
  bool _ready = false;
  int? _errorCode;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'DarkPlayer',
        onMessageReceived: (msg) {
          if (!mounted) return;
          final m = msg.message;
          if (m == 'ready') {
            _watchdog?.cancel();
            setState(() => _ready = true);
          } else if (m.startsWith('error:')) {
            _watchdog?.cancel();
            setState(() => _errorCode = int.tryParse(m.substring(6)) ?? -1);
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          // Keep the popup on the player page – never let a tap on the
          // YouTube logo navigate the whole WebView away.
          onNavigationRequest: (req) {
            if (req.isMainFrame && !req.url.startsWith(kEmbedOrigin) &&
                req.url != 'about:blank') {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted && !_ready) {
              setState(() => _errorCode = -2);
            }
          },
        ),
      )
      ..loadHtmlString(_html(widget.videoId), baseUrl: kEmbedOrigin);

    // The user already tapped our play button, so let the player autoplay.
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }

    // No "ready" message → no internet or the API script was blocked.
    _watchdog = Timer(const Duration(seconds: 15), () {
      if (mounted && !_ready && _errorCode == null) {
        setState(() => _errorCode = -2);
      }
    });
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    super.dispose();
  }

  String _html(String id) => '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
  html,body{margin:0;padding:0;height:100%;background:#000;overflow:hidden}
  #player{position:absolute;inset:0;width:100%;height:100%}
</style>
</head>
<body>
<div id="player"></div>
<script>
  var tag = document.createElement('script');
  tag.src = 'https://www.youtube.com/iframe_api';
  document.head.appendChild(tag);
  var player;
  function onYouTubeIframeAPIReady() {
    player = new YT.Player('player', {
      videoId: '$id',
      host: 'https://www.youtube.com',
      width: '100%',
      height: '100%',
      playerVars: {
        playsinline: 1,
        autoplay: 1,
        rel: 0,
        modestbranding: 1,
        controls: 1,
        fs: 0,
        origin: '$kEmbedOrigin',
        widget_referrer: '$kEmbedOrigin'
      },
      events: {
        onReady: function () { DarkPlayer.postMessage('ready'); },
        onError: function (e) { DarkPlayer.postMessage('error:' + e.data); }
      }
    });
    var f = document.getElementById('player');
    if (f && f.setAttribute) {
      f.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
    }
  }
</script>
</body>
</html>
''';

  String _explain(int code) {
    switch (code) {
      case 2:
        return 'This video link looks invalid.';
      case 5:
        return 'The player could not play this video.';
      case 100:
        return 'This video was removed or is private.';
      case 101:
      case 150:
        return 'The owner of this video does not allow it to be played inside other apps.';
      case 153:
        return 'YouTube refused the embedded player (error 153). '
            'The video may be restricted from embedding.';
      case -2:
        return 'The video could not be loaded. Check your internet connection.';
      default:
        return 'This video could not be played here (error $code).';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_errorCode != null) {
      return Container(
        color: const Color(0xFF0B1020),
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: Colors.white70, size: 34),
              const SizedBox(height: 8),
              Text(
                _explain(_errorCode!),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54)),
                    onPressed: () {
                      setState(() {
                        _errorCode = null;
                        _ready = false;
                      });
                      _controller.loadHtmlString(_html(widget.videoId),
                          baseUrl: kEmbedOrigin);
                    },
                    child: const Text('Retry'),
                  ),
                  FilledButton(
                    onPressed: () => launchUrl(
                      Uri.parse(youtubeWatchUrl(widget.videoId)),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Text('Open in YouTube'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _controller),
        if (!_ready)
          const IgnorePointer(
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: Colors.white70),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Direct video files (.mp4 / .webm)
// ---------------------------------------------------------------------------

class _DirectPlayer extends StatefulWidget {
  final String url;
  final bool autoPlay;
  const _DirectPlayer({required this.url, this.autoPlay = false});

  @override
  State<_DirectPlayer> createState() => _DirectPlayerState();
}

class _DirectPlayerState extends State<_DirectPlayer> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final uri = Uri.tryParse(widget.url);
    if (uri == null || !uri.hasScheme) {
      _failed = true;
      return;
    }
    final c = VideoPlayerController.networkUrl(uri);
    _c = c;
    c.initialize().then((_) {
      if (widget.autoPlay) c.play();
      if (mounted) setState(() {});
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
    c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (_failed || c == null) {
      return Container(
        color: const Color(0xFF0B1020),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: const Text(
          'This video could not be played.',
          style: TextStyle(color: Colors.white),
        ),
      );
    }
    if (!c.value.isInitialized) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
              strokeWidth: 2.5, color: Colors.white70),
        ),
      );
    }
    final playing = c.value.isPlaying;
    return Container(
      color: Colors.black,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
              child: VideoPlayer(c),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => playing ? c.pause() : c.play(),
            child: AnimatedOpacity(
              opacity: playing ? 0 : 1,
              duration: const Duration(milliseconds: 150),
              child: const Center(
                child: Icon(Icons.play_circle_fill_rounded,
                    size: 64, color: Colors.white),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: VideoProgressIndicator(
              c,
              allowScrubbing: true,
              padding: const EdgeInsets.fromLTRB(0, 8, 0, 0),
              colors: VideoProgressColors(
                playedColor: Pal.accent,
                bufferedColor: Colors.white30,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
