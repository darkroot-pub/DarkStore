import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/state/announce_provider.dart';
import '../../../../data/models/publish_guide_config.dart';
import '../../../../theme/palette.dart';
import '../../../../widgets/store_scaffold.dart';
import '../../../../widgets/video_popup.dart';

/// "How to publish your own app": intro, a video (YouTube or direct file, set in the admin
/// panel), the numbered steps and a button into the real submit form. Everything is written
/// in admin panel -> Publish guide; without it the built-in text shows.
class PublishGuideScreen extends ConsumerWidget {
  const PublishGuideScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(publishGuideProvider).valueOrNull ?? const PublishGuideConfig();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StoreBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                child: Row(children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => context.canPop() ? context.pop() : context.go('/apps'),
                    icon: Icon(Icons.arrow_back_rounded, color: Pal.ink),
                  ),
                  Expanded(
                    child: Text(
                      cfg.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Pal.ink, fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                ]),
              ),
              Expanded(
                child: cfg.enabled
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        children: [
                          _Hero(cfg: cfg),
                          if (cfg.hasVideo) ...[
                            const SizedBox(height: 18),
                            Text(cfg.videoTitle,
                                style: TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            // key: a new link from the admin replaces the player, not just its text
                            InlineTrailer(key: ValueKey(cfg.videoUrl), url: cfg.videoUrl),
                          ],
                          const SizedBox(height: 22),
                          Text('Step by step',
                              style: TextStyle(color: Pal.ink, fontSize: 17, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 10),
                          for (var i = 0; i < cfg.steps.length; i++)
                            _StepTile(
                              n: i + 1,
                              step: cfg.steps[i],
                              last: i == cfg.steps.length - 1,
                            ),
                          if (cfg.footerNote.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(cfg.footerNote,
                                style: TextStyle(color: Pal.sub, fontSize: 12.5, height: 1.4)),
                          ],
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 52,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Pal.accentFill,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                              ),
                              onPressed: () => context.push('/submit'),
                              icon: const Icon(Icons.upload_rounded, color: Colors.white),
                              label: Text(cfg.ctaLabel,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            'This guide is not available right now.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Pal.sub, height: 1.4),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  final PublishGuideConfig cfg;
  const _Hero({required this.cfg});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Pal.accent, Pal.accent.withOpacity(.72)],
        ),
        boxShadow: [
          BoxShadow(color: Pal.accent.withOpacity(.28), blurRadius: 16, offset: const Offset(0, 8)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.22),
                borderRadius: BorderRadius.circular(14),
              ),
              child: cfg.noticeEmoji.isNotEmpty
                  ? Text(cfg.noticeEmoji, style: const TextStyle(fontSize: 24))
                  : const Icon(Icons.rocket_launch_rounded, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                cfg.intro,
                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  final int n;
  final GuideStep step;
  final bool last;
  const _StepTile({required this.n, required this.step, required this.last});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Step $n. ${step.title}. ${step.body}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 34,
              child: Column(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Pal.accent, shape: BoxShape.circle),
                    child: Text('$n',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: Pal.accent.withOpacity(.25),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (step.title.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(step.title,
                            style: TextStyle(color: Pal.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                      ),
                    if (step.body.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(step.body,
                            style: TextStyle(color: Pal.sub, fontSize: 13.5, height: 1.4)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
