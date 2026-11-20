import 'dart:async';
import 'dart:ui';

import 'package:flutter/scheduler.dart';

/// Lets background work start only when the screen is calm.
///
/// Listens to the engine's real frame timings. A frame that took longer than [slowMs] marks the
/// moment as "busy" (the user is scrolling, a page is animating, images are decoding). The gate
/// opens once nothing slow has happened for [quiet]. It never waits longer than [max], so a
/// permanently busy screen cannot block the catalogue forever.
///
/// Used before each heavy ingest step (Orion parse, F-Droid download + parse), not during one.
class IngestGate {
  IngestGate._();

  static const int slowMs = 24;
  static DateTime _lastSlow = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _listening = false;

  static void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      if (t.totalSpan.inMilliseconds > slowMs) {
        _lastSlow = DateTime.now();
        break;
      }
    }
  }

  /// Call once at start-up (safe to call again).
  static void start() {
    if (_listening) return;
    _listening = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  /// Completes when the last slow frame is older than [quiet] (or after [max]).
  static Future<void> calm({
    Duration quiet = const Duration(milliseconds: 700),
    Duration max = const Duration(seconds: 6),
  }) async {
    start();
    final deadline = DateTime.now().add(max);
    while (DateTime.now().isBefore(deadline)) {
      if (DateTime.now().difference(_lastSlow) >= quiet) return;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
