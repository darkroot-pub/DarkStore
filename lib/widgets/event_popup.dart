import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/services/event_service.dart';
import '../core/utils/image_url.dart';
import '../data/models/event_config.dart';
import 'video_popup.dart';

/// Event popup in a game-lobby style: just the poster floating on the dimmed
/// screen. No card, no panel, and a plain ✕ with no button background.
Future<void> showEventPopup(BuildContext context, EventConfig e,
    {bool markSeen = true}) async {
  if (markSeen && e.showOnce) {
    EventService.instance.markSeen(e);
  }
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withOpacity(0.82),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (ctx, _, __) => _EventPopup(event: e),
    transitionBuilder: (ctx, anim, _, child) {
      final c = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.86, end: 1).animate(c),
          child: child,
        ),
      );
    },
  );
}

class _EventPopup extends StatelessWidget {
  final EventConfig event;
  const _EventPopup({required this.event});

  Future<void> _cta(BuildContext context) async {
    final nav = Navigator.of(context);
    nav.pop();
    final router = GoRouter.of(context);
    if (event.targetType == 'app' && event.targetValue.isNotEmpty) {
      router.push('/app/${event.targetValue}');
    } else if (event.targetType == 'link' &&
        event.targetValue.startsWith('http')) {
      await launchUrl(Uri.parse(event.targetValue),
          mode: LaunchMode.externalApplication);
    }
  }

  static const _shadow = [Shadow(color: Colors.black87, blurRadius: 10)];

  Widget _poster(double w, double maxH) {
    final url = event.mediaUrl;
    if (event.mediaType == 'video' && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(width: w, child: InlineTrailer(url: url)),
      );
    }
    if (event.mediaType == 'image' && url.startsWith('http')) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: CachedNetworkImage(
            imageUrl: normalizeImageUrl(url),
            httpHeaders: kImageHeaders,
            width: w,
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            placeholder: (_, __) => SizedBox(
                width: w,
                height: w * 1.2,
                child: const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white70))),
            errorWidget: (_, __, ___) => SizedBox(
                width: w,
                height: w,
                child: const Icon(Icons.image_not_supported_outlined,
                    color: Colors.white54, size: 40)),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final w = (size.width - 44).clamp(240.0, 400.0);
    final hasMedia = event.mediaType != 'none' && event.mediaUrl.isNotEmpty;
    final hasText = event.title.isNotEmpty || event.message.isNotEmpty;
    final hasCta = event.targetType != 'none' &&
        event.targetValue.isNotEmpty &&
        event.buttonText.isNotEmpty;

    final text = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (event.title.isNotEmpty)
          Text(event.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: .3,
                  shadows: _shadow)),
        if (event.message.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(event.message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.4,
                  shadows: _shadow)),
        ],
      ],
    );

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: SizedBox(
              width: w,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: hasMedia ? _poster(w, size.height * 0.68) : const SizedBox.shrink(),
                      ),
                      // Plain ✕ — no circle, no background.
                      Positioned(
                        top: -22,
                        right: -10,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => Navigator.of(context).pop(),
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.close_rounded,
                                color: Colors.white, size: 32, shadows: _shadow),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasText)
                    Padding(
                      padding: EdgeInsets.only(top: hasMedia ? 14 : 36),
                      child: text,
                    ),
                  if (hasCta)
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: GestureDetector(
                        onTap: () => _cta(context),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 190),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 34, vertical: 13),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(30),
                            gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0xFFFFE08A), Color(0xFFF59E0B)]),
                            boxShadow: [
                              BoxShadow(
                                  color: const Color(0xFFF59E0B).withOpacity(.55),
                                  blurRadius: 18,
                                  offset: const Offset(0, 4)),
                            ],
                          ),
                          child: Text(event.buttonText.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Color(0xFF3B2300),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
