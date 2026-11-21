import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../utils/share_links.dart';

/// Deep links without app_links plugin (compatible with Flutter 3.24 CI).
///
/// A link that arrives while the app is still starting (splash / login) is
/// KEPT and opened as soon as the Home tab is on screen. Before, the link
/// pushed the app page at once and the splash screen's own `go('/apps')` then
/// replaced the whole stack: the page opened, started loading and vanished.
class DeepLinkService {
  DeepLinkService._();
  static final instance = DeepLinkService._();

  static const _ch = MethodChannel('com.darkstore.darkroot/links');
  GoRouter? _router;
  bool _attached = false;

  /// App id waiting for the app to be ready (set by a link, cleared on open).
  String? _pendingAppId;

  // The same intent can reach us twice (onLink + getInitialLink): open once.
  String? _lastRaw;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Pages a link may NOT be opened on top of (the app is not ready yet).
  static const _notReady = {'/', '/splash', '/onboarding', '/login', '/verify-email', '/suspended'};

  Future<void> attach(GoRouter router) async {
    if (_attached) return;
    _attached = true;
    _router = router;
    router.routerDelegate.addListener(_tryOpenPending);
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'onLink' && call.arguments is String) {
        _handleString(call.arguments as String);
      }
    });
    try {
      final initial = await _ch.invokeMethod<String>('getInitialLink');
      if (initial != null && initial.isNotEmpty) {
        _handleString(initial);
      }
    } catch (e) {
      debugPrint('getInitialLink: $e');
    }
  }

  String _location(GoRouter r) {
    try {
      return r.routerDelegate.currentConfiguration.uri.path;
    } catch (_) {
      return r.routeInformationProvider.value.uri.path;
    }
  }

  void _handleString(String raw) {
    final now = DateTime.now();
    if (raw == _lastRaw && now.difference(_lastAt) < const Duration(seconds: 2)) {
      return;
    }
    _lastRaw = raw;
    _lastAt = now;
    debugPrint('Deep link: $raw');
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    final appId = ShareLinks.parseAppId(uri);
    if (appId != null) {
      _pendingAppId = appId;
      _tryOpenPending();
      return;
    }
    final code = ShareLinks.parseInviteCode(uri);
    if (code != null) {
      debugPrint('Invite code from link: $code');
    }
  }

  /// Opens the waiting app page once the app can show it. Safe to call often.
  void _tryOpenPending() {
    final id = _pendingAppId;
    final r = _router;
    if (id == null || r == null) return;
    final loc = _location(r);
    if (_notReady.contains(loc)) return; // splash / login still running: wait
    if (loc == '/apps') {
      // Home is underneath, so Back from the app page lands on Home.
      _pendingAppId = null;
      scheduleMicrotask(() => r.push('/app/${Uri.encodeComponent(id)}'));
      return;
    }
    // Any other page: put Home underneath first. The router tells us when
    // Home is there (this method runs again) and the page is pushed then.
    scheduleMicrotask(() => r.go('/apps'));
  }
}
