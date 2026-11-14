import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// One place that knows whether the phone really has internet.
///
/// "Connected to Wi-Fi" is not the same as "internet works" (no data, captive portal),
/// so after the system says a network is up this also checks that a name can be
/// resolved. When it cannot tell, it never claims "offline": a wrong "offline" would
/// block people, a late one only delays a banner. Requests that succeed or fail with a
/// network error report here too ([reportSuccess], [reportNetworkError]).
class Net {
  Net._();

  /// `true` while the internet looks reachable. Starts optimistic.
  static final ValueNotifier<bool> online = ValueNotifier<bool>(true);

  static bool get isOnline => online.value;

  static final StreamController<void> _back = StreamController<void>.broadcast();

  /// Fires once each time the internet comes back after being gone. Live data
  /// streams listen to this and refresh themselves.
  static Stream<void> get reconnected => _back.stream;

  static StreamSubscription<List<ConnectivityResult>>? _sub;
  static Timer? _probe;
  static bool _started = false;
  static bool _checking = false;
  static DateTime _lastOk = DateTime.fromMillisecondsSinceEpoch(0);

  /// Starts watching. Safe to call more than once.
  static void start() {
    if (_started) return;
    _started = true;
    unawaited(_check());
    try {
      _sub = Connectivity().onConnectivityChanged.listen((_) => unawaited(_check()));
    } catch (e) {
      debugPrint('Net: connectivity stream unavailable: $e');
    }
  }

  /// A request just worked: the internet is there, whatever the probe said.
  static void reportSuccess() {
    _lastOk = DateTime.now();
    if (!online.value) _set(true);
  }

  /// A request failed with something that looks like "no connection": look again now.
  static void reportNetworkError() {
    if (_started) unawaited(_check());
  }

  static Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    var up = true;
    try {
      final r = await Connectivity().checkConnectivity();
      final none = r.isEmpty || r.every((x) => x == ConnectivityResult.none);
      if (none) {
        up = false;
      } else if (DateTime.now().difference(_lastOk) > const Duration(seconds: 20)) {
        up = await _reachable();
      }
    } catch (_) {
      up = true; // cannot tell: do not claim offline
    }
    _checking = false;
    _set(up);
    _probe?.cancel();
    if (!up) _probe = Timer(const Duration(seconds: 6), () => unawaited(_check()));
  }

  static Future<bool> _reachable() async {
    for (final host in const ['google.com', 'cloudflare.com']) {
      try {
        final r = await InternetAddress.lookup(host).timeout(const Duration(seconds: 4));
        if (r.isNotEmpty && r.first.rawAddress.isNotEmpty) return true;
      } on SocketException {
        // try the next name
      } on TimeoutException {
        // try the next name
      }
    }
    return false;
  }

  static void _set(bool up) {
    if (online.value == up) return;
    online.value = up;
    if (up) _back.add(null);
  }

  /// Stops watching (tests).
  @visibleForTesting
  static Future<void> stop() async {
    await _sub?.cancel();
    _probe?.cancel();
    _started = false;
  }
}
