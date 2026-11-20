import 'dart:io';

/// Duty-cycle limiter for background parsing (runs INSIDE an ingest isolate).
///
/// A phone has few cores. A parser that spins one core at 100 % for ten seconds starves the
/// render and raster threads, heats the SoC and gets throttled, and that is what the user feels
/// as lag. This works for [workMs], then sleeps [restMs] (the isolate's own thread only), which
/// caps the parser at ~70 % of one core. The catalogue still finishes quickly and the UI always
/// has a free core to draw on.
class IngestPacer {
  final int workMs;
  final int restMs;
  final Stopwatch _sw = Stopwatch()..start();

  IngestPacer({this.workMs = 22, this.restMs = 9});

  /// Call often (e.g. once per record). Sleeps only when the work slice is used up.
  void tick() {
    if (_sw.elapsedMilliseconds >= workMs) {
      sleep(Duration(milliseconds: restMs));
      _sw.reset();
    }
  }
}
