import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../theme/palette.dart';
import '../../../../widgets/skeleton.dart';
import '../../data/auction_progress.dart';
import 'auction_parts.dart';

const _tips = [
  'Points are only spent if you win. If you lose, you keep them.',
  'You can raise your bid any time, but never lower it.',
  'The highest bid wins the Home banner. A tie goes to the earlier bid.',
  'Watch ads during a round to earn points and unlock bidding.',
];

/// What the person sees while the auction page opens for the first time: the real percentage, the step in
/// progress with the steps already done ticked, how long it has taken, one useful tip, and (after a while)
/// an honest "slow connection" note with a retry. The percentage follows the real request steps
/// ([AuctionLoadProgress]); the wait for the server cannot be measured, so the bar stays at 30 % until it answers.
class AuctionLoading extends StatefulWidget {
  final VoidCallback onRetry;
  const AuctionLoading({super.key, required this.onRetry});

  @override
  State<AuctionLoading> createState() => _AuctionLoadingState();
}

class _AuctionLoadingState extends State<AuctionLoading> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static const _steps = <(String, LoadStep)>[
    ('Connecting to DarkStore', LoadStep.connected),
    ('Checking your sign-in', LoadStep.signedIn),
    ('Getting the auction from the server', LoadStep.answered),
    ('Preparing your page', LoadStep.ready),
  ];

  @override
  Widget build(BuildContext context) {
    final prog = AuctionLoadProgress.instance;
    return ValueListenableBuilder<LoadStep>(
      valueListenable: prog,
      builder: (context, step, _) {
        final pct = prog.percent;
        final secs = DateTime.now().difference(prog.startedAt).inSeconds;
        var activeShown = false;
        final rows = <Widget>[];
        for (final (label, target) in _steps) {
          final done = step.index >= target.index;
          final active = !done && !activeShown;
          if (active) activeShown = true;
          rows.add(_StepRow(label: label, done: done, active: active));
        }
        final active = _steps.firstWhere((e) => step.index < e.$2.index, orElse: () => _steps.last).$1;
        return ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Sp.gutter, Sp.sm, Sp.gutter, Sp.xxxl),
          children: [
            AuctionCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Semantics(
                  liveRegion: true,
                  label: 'Opening the auction, $pct percent. $active',
                  child: ExcludeSemantics(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Expanded(child: Text('Opening the auction', style: Ty.title)),
                      Text('$pct%',
                          style: Ty.headline.copyWith(
                              color: Pal.accentText, fontFeatures: const [FontFeature.tabularFigures()])),
                    ]),
                  ),
                ),
                const SizedBox(height: Sp.md),
                ClipRRect(
                  borderRadius: Rd.chip,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: pct / 100),
                    duration: Mo.slow,
                    curve: Mo.out,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 10,
                      backgroundColor: Pal.line,
                      color: Pal.accent,
                    ),
                  ),
                ),
                const SizedBox(height: Sp.md),
                ...rows,
                const SizedBox(height: Sp.xs),
                Text('${secs}s', style: Ty.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                if (secs >= 8) ...[
                  const SizedBox(height: Sp.md),
                  InfoNote(
                    live: true,
                    icon: Icons.network_check_rounded,
                    tone: Pal.warning,
                    text: secs < 16
                        ? 'This is taking longer than usual. Your connection or the server may be slow. Still trying...'
                        : 'Still waiting for the server (${secs}s). You can try again, or check your internet.',
                  ),
                ],
                if (secs >= 16) ...[
                  const SizedBox(height: Sp.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: widget.onRetry,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ),
                ],
              ]),
            ),
            const SizedBox(height: Sp.md),
            AuctionCard(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.lightbulb_outline_rounded, size: 20, color: Pal.gold),
                const SizedBox(width: Sp.sm + 2),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Mo.slow,
                    child: Text(_tips[(secs ~/ 4) % _tips.length],
                        key: ValueKey((secs ~/ 4) % _tips.length), style: Ty.body),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: Sp.md),
            const SkeletonScope(
              child: Column(children: [
                Skeleton(height: 120, radius: Rd.lg),
                SizedBox(height: Sp.md),
                Skeleton(height: 160, radius: Rd.lg),
              ]),
            ),
          ],
        );
      },
    );
  }
}

class _StepRow extends StatelessWidget {
  final String label;
  final bool done, active;
  const _StepRow({required this.label, required this.done, required this.active});

  @override
  Widget build(BuildContext context) {
    final Widget icon = done
        ? Icon(Icons.check_circle_rounded, size: 18, color: Pal.success)
        : active
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
            : Icon(Icons.radio_button_unchecked_rounded, size: 18, color: Pal.mute);
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.xs + 2),
      child: Row(children: [
        icon,
        const SizedBox(width: Sp.sm + 2),
        Expanded(
          child: Text(label,
              style: Ty.small.copyWith(
                  color: done || active ? Pal.ink : Pal.mute, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
        ),
      ]),
    );
  }
}
