import 'dart:async';

import 'package:flutter/material.dart';

import '../core/utils/image_cache.dart';
import '../features/splash/splash_screen.dart';

/// First thing on screen: the opening animation, drawn on the very first frame.
/// The heavy start-up work (Firebase, Supabase, saved login, last app list)
/// runs behind it, in parallel with the animation, instead of in front of it.
/// When BOTH are finished the real app fades in and the router skips its own
/// splash. Before, the user stared at a black screen for the whole start-up.
class BootGate extends StatefulWidget {
  final Future<List<String>> Function() boot;
  final Widget Function(List<String> result) builder;
  final VoidCallback onShown;

  /// True once the animation has been played (the router's splash then hands
  /// over at once).
  static bool introPlayed = false;

  const BootGate(
      {super.key, required this.boot, required this.builder, required this.onShown});

  @override
  State<BootGate> createState() => _BootGateState();
}

class _BootGateState extends State<BootGate> {
  List<String>? _result;
  Object? _error;
  bool _animDone = false;
  bool _shownCalled = false;

  @override
  void initState() {
    super.initState();
    unawaited(ImageDisk.init()); // so cached pictures are found synchronously
    _run();
  }

  Future<void> _run() async {
    try {
      final r = await widget.boot();
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _result != null && _animDone;
    if (ready) {
      BootGate.introPlayed = true;
      if (!_shownCalled) {
        _shownCalled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onShown());
      }
    }
    Widget child;
    if (_error != null && _animDone) {
      child = MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('DarkStore could not start',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text('$_error', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    setState(() => _error = null);
                    _run();
                  },
                  child: const Text('Try again'),
                ),
              ]),
            ),
          ),
        ),
        key: const ValueKey('error'),
      );
    } else if (ready) {
      child = KeyedSubtree(key: const ValueKey('app'), child: widget.builder(_result!));
    } else {
      child = MaterialApp(
        key: const ValueKey('intro'),
        debugShowCheckedModeBanner: false,
        home: IntroAnimation(onFinished: () {
          if (mounted && !_animDone) setState(() => _animDone = true);
        }),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOut,
      layoutBuilder: (cur, prev) =>
          Stack(fit: StackFit.expand, children: [...prev, if (cur != null) cur]),
      child: child,
    );
  }
}
