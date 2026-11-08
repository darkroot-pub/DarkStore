import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:unity_ads_plugin/unity_ads_plugin.dart';

enum AdOutcome { completed, skipped, failed }

/// Unity Ads rewarded video: init, load, show, preload-next, retry with backoff,
/// and lifecycle-safe reloading. Never shows an ad by itself — only [show] does,
/// and only when the user tapped. No impressions or completions are ever faked.
class AdsService with WidgetsBindingObserver {
  AdsService._();
  static final instance = AdsService._();

  final ValueNotifier<bool> ready = ValueNotifier(false);

  /// Last real error from Unity (shown to the user so a stuck "loading" is never a mystery).
  String lastError = '';

  bool _inited = false, _loading = false, _showing = false, _observing = false;
  Future<bool>? _initFuture;
  String _placement = '';
  int _attempt = 0, _loadId = 0;
  Timer? _retry, _watchdog;

  bool get isReady => ready.value;
  bool get isInited => _inited;
  String get placement => _placement;

  Future<bool> ensureInit({required String gameId, required String placementId, required bool testMode}) async {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (placementId != _placement) {
      _placement = placementId;
      ready.value = false;
      _loading = false;
    }
    if (_inited) {
      if (!ready.value) load();
      return true;
    }
    // Share ONE init between the startup preload and the unlock sheet (a second call used to be refused).
    _initFuture ??= _doInit(gameId, testMode);
    final ok = await _initFuture!;
    if (!ok) _initFuture = null; // allow a fresh try
    if (ok) load();
    return ok;
  }

  Future<bool> _doInit(String gameId, bool testMode) {
    final c = Completer<bool>();
    try {
      UnityAds.init(
        gameId: gameId,
        testMode: testMode,
        onComplete: () {
          _inited = true;
          lastError = '';
          if (!c.isCompleted) c.complete(true);
        },
        onFailed: (error, message) {
          lastError = 'Unity init failed: $error $message';
          debugPrint(lastError);
          if (!c.isCompleted) c.complete(false);
        },
      );
    } catch (e) {
      lastError = 'Unity init error: $e';
      if (!c.isCompleted) c.complete(false);
    }
    return c.future.timeout(const Duration(seconds: 25), onTimeout: () {
      lastError = 'Unity did not answer the init request (check internet / Game ID).';
      return false;
    });
  }

  void load() {
    if (!_inited || _loading || _showing || ready.value || _placement.isEmpty) return;
    _loading = true;
    final id = ++_loadId;
    // If Unity never calls back, do not stay "loading" forever.
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 25), () {
      if (_loading && id == _loadId) {
        _loading = false;
        lastError = 'Unity did not answer the ad request for "$_placement".';
        _scheduleRetry();
      }
    });
    try {
      UnityAds.load(
        placementId: _placement,
        onComplete: (p) {
          if (id != _loadId) return;
          _watchdog?.cancel();
          _loading = false;
          _attempt = 0;
          lastError = '';
          ready.value = true;
        },
        onFailed: (p, error, message) {
          if (id != _loadId) return;
          _watchdog?.cancel();
          _loading = false;
          ready.value = false;
          lastError = 'Ad "$p" failed to load: $error $message';
          debugPrint(lastError);
          _scheduleRetry();
        },
      );
    } catch (e) {
      _watchdog?.cancel();
      _loading = false;
      lastError = 'Ad load error: $e';
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    final secs = min(60, 2 << min(_attempt, 5)); // 2,4,8,16,32,60 s
    _attempt++;
    _retry = Timer(Duration(seconds: secs), load);
  }

  /// Waits (bounded) until an ad is loaded. Returns false when none is available.
  Future<bool> waitReady({Duration timeout = const Duration(seconds: 25)}) async {
    if (ready.value) return true;
    _retry?.cancel();
    load();
    final c = Completer<bool>();
    void l() {
      if (ready.value && !c.isCompleted) c.complete(true);
    }

    ready.addListener(l);
    final ok = await c.future.timeout(timeout, onTimeout: () => false);
    ready.removeListener(l);
    return ok;
  }

  /// Shows the loaded rewarded ad. [serverId] is echoed back to our server by Unity (S2S `sid`).
  Future<AdOutcome> show({required String serverId, VoidCallback? onShown}) async {
    if (!ready.value || _showing) return AdOutcome.failed;
    _showing = true;
    ready.value = false;
    final c = Completer<AdOutcome>();
    void done(AdOutcome o) {
      if (!c.isCompleted) c.complete(o);
    }

    try {
      UnityAds.showVideoAd(
        placementId: _placement,
        serverId: serverId,
        onStart: (id) => onShown?.call(),
        onClick: (id) {},
        onSkipped: (id) => done(AdOutcome.skipped),
        onComplete: (id) => done(AdOutcome.completed),
        onFailed: (id, error, message) {
          lastError = 'Ad failed to show: $error $message';
          debugPrint(lastError);
          done(AdOutcome.failed);
        },
      );
    } catch (e) {
      lastError = 'Ad show error: $e';
      done(AdOutcome.failed);
    }
    final r = await c.future.timeout(const Duration(minutes: 3), onTimeout: () => AdOutcome.failed);
    _showing = false;
    load(); // preload the next one
    return r;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _inited && !ready.value && !_showing) load();
  }

  void dispose() {
    _retry?.cancel();
    _watchdog?.cancel();
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _observing = false;
  }
}
