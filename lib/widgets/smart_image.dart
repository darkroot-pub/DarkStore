import 'dart:io';

import 'package:flutter/material.dart';
import 'skeleton.dart';

import '../core/state/perf_settings.dart';
import '../core/utils/image_cache.dart';
import '../core/utils/image_url.dart';
import '../theme/palette.dart';

double _hue(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = ((h << 5) - h + c) & 0x7FFFFFFF;
  }
  return (h % 360).toDouble();
}

/// The one image widget of DarkStore (icons, screenshots, banners, avatars).
///
///  * links are cleaned first ([normalizeImageUrl])
///  * the file comes from [ImageHub]: memory -> disk -> network, with a
///    proxy fallback for slow / blocked hosts
///  * in-memory hits are immediate; disk lookups are asynchronous so image
///    widgets never block the UI with synchronous file-system checks
///  * decoded at the size it is drawn (small memory, smooth scrolling)
///  * when every address fails: a coloured monogram, or a "tap to retry" box
class SmartImage extends StatefulWidget {
  final String url;

  /// Used for the monogram fallback (first letter). Empty = Android icon.
  final String name;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;

  /// Requested pixel width (default: drawn size x device pixel ratio).
  final int? px;

  /// Show "Tap to retry" instead of the monogram when loading failed.
  final bool showRetry;

  const SmartImage(
    this.url, {
    super.key,
    this.name = '',
    this.width,
    this.height,
    this.radius = 0,
    this.fit = BoxFit.cover,
    this.px,
    this.showRetry = false,
  });

  @override
  State<SmartImage> createState() => _SmartImageState();
}

class _SmartImageState extends State<SmartImage> {
  File? _file;
  bool _failed = false;
  bool _rejected = false;
  int _gen = 0;
  int _px = 256;
  bool _started = false;
  ImageRequest? _req;

  /// Orion's fixed sizes: small pictures (icons) always 256 px so every size
  /// shares one cache entry, screenshots 720 px, big art 1280 px.
  int _calcPx(BuildContext context) {
    if (widget.px != null) return ImageHub.bucket(widget.px!);
    final w = widget.width, h = widget.height;
    final side = [w, h]
        .whereType<double>()
        .where((v) => v.isFinite && v > 0)
        .fold<double>(0, (a, b) => a > b ? a : b);
    if (side > 0 && side <= 140) return 256;
    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final need = (side > 0 ? side : 300) * dpr;
    return need <= 720 ? 720 : 1280;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _resolve();
    }
  }

  @override
  void didUpdateWidget(covariant SmartImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _rejected = false;
      _resolve();
    }
  }

  void _resolve() {
    _req?.cancel();
    _req = null;
    _px = _calcPx(context);
    final u = normalizeImageUrl(widget.url);
    if (!isNetworkImageUrl(u) || ImageHub.isDead(widget.url, _px)) {
      _file = null;
      _failed = true;
      return;
    }
    // Disk lookups are asynchronous in ImageHub. Never call existsSync from
    // didChangeDependencies: a newly-built feed can create many image widgets
    // in one frame, and synchronous file I/O causes visible scroll jank.
    _file = null;
    _failed = false;
    final gen = ++_gen;
    final req = ImageHub.request(widget.url, px: _px);
    _req = req;
    req.future.then((file) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _file = file;
        _failed = file == null;
      });
    });
  }

  @override
  void dispose() {
    // scrolled away before its turn: the request is withdrawn
    _req?.cancel();
    super.dispose();
  }

  void _onBroken() {
    if (_rejected) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    _rejected = true;
    ImageHub.reject(widget.url, _px).then((_) {
      if (!mounted) return;
      setState(() {
        _file = null;
        _failed = false;
      });
      _resolve();
    });
  }

  Widget _skeleton() {
    final h = widget.height ?? 0;
    // big pictures (banners, screenshots) get the shared shimmer; small icons a quiet flat block
    if (h >= 100) {
      return SkeletonScope(
        child: Skeleton(width: widget.width, height: h, radius: 0),
      );
    }
    return Container(width: widget.width, height: widget.height, color: Pal.field);
  }

  Widget _fallback() {
    if (widget.showRetry) {
      return GestureDetector(
        onTap: () {
          ImageHub.forget(widget.url, _px);
          _rejected = false;
          setState(() {
            _failed = false;
            _file = null;
          });
          _resolve();
        },
        child: Container(
          width: widget.width,
          height: widget.height,
          color: Pal.field,
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.refresh_rounded, color: Pal.mute),
            const SizedBox(height: 4),
            Text('Tap to retry',
                style: TextStyle(fontSize: 11, color: Pal.mute)),
          ]),
        ),
      );
    }
    final size = widget.width ?? widget.height ?? 48;
    if (widget.name.isEmpty) {
      return Container(
        width: widget.width,
        height: widget.height,
        color: Pal.soft,
        alignment: Alignment.center,
        child: Icon(Icons.android, size: size.isFinite ? size * .5 : 24, color: Pal.mute),
      );
    }
    final h = _hue(widget.name);
    return Container(
      width: widget.width,
      height: widget.height,
      color: HSLColor.fromAHSL(1, h, .5, Pal.dark ? .28 : .87).toColor(),
      alignment: Alignment.center,
      child: Text(
        widget.name.characters.first.toUpperCase(),
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: (size.isFinite ? size : 48) * .42,
          color: HSLColor.fromAHSL(1, h, .6, Pal.dark ? .8 : .36).toColor(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_file != null) {
      final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
      final w = widget.width, h = widget.height;
      int? cw, ch;
      if (w != null && w.isFinite && w > 0) {
        cw = (w * dpr).round();
      } else if (h != null && h.isFinite && h > 0) {
        ch = (h * dpr).round();
      }
      body = Image.file(
        _file!,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: cw,
        cacheHeight: ch,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, sync) {
          final ms = PerfSettings.fadeMs;
          // already in memory (or Lite / animations off): no fade, no blink
          if (sync || ms == 0) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0 : 1,
            duration: Duration(milliseconds: ms),
            curve: Curves.easeOut,
            child: child,
          );
        },
        errorBuilder: (_, __, ___) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _onBroken();
          });
          return _skeleton();
        },
      );
    } else if (_failed) {
      body = _fallback();
    } else {
      body = _skeleton();
    }
    return widget.radius > 0
        ? ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: body)
        : body;
  }
}
