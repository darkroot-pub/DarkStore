import 'package:flutter/material.dart';

/// Shared "smart chrome" state: hides the bottom bar while the user scrolls
/// down, brings it back on the slightest scroll up, and lets a re-tap on a
/// tab scroll that tab back to the top.
class Chrome {
  Chrome._();

  /// Whether the floating bottom navigation bar is visible.
  static final ValueNotifier<bool> navVisible = ValueNotifier<bool>(true);

  static final Map<int, VoidCallback> _topHandlers = <int, VoidCallback>{};
  static double _acc = 0;

  static void showNav() {
    _acc = 0;
    if (!navVisible.value) navVisible.value = true;
  }

  static void _hideNav() {
    if (navVisible.value) navVisible.value = false;
  }

  /// Feed this from a [NotificationListener] placed above the tab pages.
  /// Always returns false so the notification keeps bubbling.
  static bool onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final m = n.metrics;
    if (n is ScrollUpdateNotification) {
      final d = n.scrollDelta ?? 0;
      if (m.pixels <= m.minScrollExtent + 24) {
        showNav();
        return false;
      }
      if (m.outOfRange || d == 0) return false;
      // Accumulate in one direction so tiny jitters never flip the bar.
      _acc = ((d > 0) == (_acc > 0)) ? _acc + d : d;
      if (_acc > 28 && m.pixels > 120) {
        _hideNav();
      } else if (_acc < -18) {
        showNav();
      }
    } else if (n is ScrollEndNotification) {
      if (m.pixels <= m.minScrollExtent + 24) showNav();
    }
    return false;
  }

  // ---- re-tap tab → scroll to top ----------------------------------------

  static void registerTop(int tab, VoidCallback cb) => _topHandlers[tab] = cb;

  static void unregisterTop(int tab, VoidCallback cb) {
    if (_topHandlers[tab] == cb) _topHandlers.remove(tab);
  }

  static void scrollTop(int tab) => _topHandlers[tab]?.call();

  /// Smoothly scrolls [c] to the top. Very long lists first jump close to the
  /// top so the animation stays short and light.
  static Future<void> animateToTop(ScrollController c) async {
    if (!c.hasClients) return;
    final p = c.position;
    if (p.pixels <= 0) return;
    if (p.pixels > 4000) c.jumpTo(1800);
    await c.animateTo(0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic);
  }
}
