import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PerfMode { auto, lite, balanced, boost }

/// Performance + motion switches (same idea as Orion Store's settings):
///  * Lite     : no endless decorative motion, no image fade, smaller image memory
///  * Balanced : default
///  * Boost    : keeps more decoded images in memory, so scrolling back never reloads
///  * Auto     : Lite on low-RAM phones, otherwise Balanced
/// "Disable animations" makes every transition snap. Read anywhere through the
/// static getters; the notifiers let the Settings screen rebuild.
class PerfSettings {
  PerfSettings._();

  static final ValueNotifier<PerfMode> mode = ValueNotifier(PerfMode.auto);
  static final ValueNotifier<bool> noAnim = ValueNotifier(false);
  static final ValueNotifier<bool> haptics = ValueNotifier(true);

  /// "Hide system bars": true = immersive full screen (status + navigation bar hidden, a swipe
  /// from the edge shows them briefly). false = edge-to-edge: bars stay but are see-through.
  static final ValueNotifier<bool> fullScreen = ValueNotifier(false);

  /// "Smooth motion": prefer the display's highest refresh rate (default on).
  static final ValueNotifier<bool> highRefresh = ValueNotifier(true);
  static const MethodChannel _display = MethodChannel('com.darkstore.darkroot/display');
  static bool lowEnd = false;

  static bool _loaded = false;

  static PerfMode get effective => mode.value == PerfMode.auto
      ? (lowEnd ? PerfMode.lite : PerfMode.balanced)
      : mode.value;

  /// Endless decorative motion (banner auto-advance, pulses) stops.
  static bool get calm => noAnim.value || effective == PerfMode.lite;

  /// Image fade-in time; 0 in Lite / with animations off.
  static int get fadeMs => calm ? 0 : 150;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final m = p.getString('perf_mode') ?? 'auto';
      mode.value = PerfMode.values.firstWhere((e) => e.name == m,
          orElse: () => PerfMode.auto);
      noAnim.value = p.getBool('perf_no_anim') ?? false;
      haptics.value = p.getBool('perf_haptics') ?? true;
      highRefresh.value = p.getBool('perf_high_refresh') ?? true;
      fullScreen.value = p.getBool('perf_full_screen') ?? false;
    } catch (_) {}
    try {
      final a = await DeviceInfoPlugin().androidInfo;
      lowEnd = a.isLowRamDevice; // Android's own low-RAM flag
    } catch (_) {}
    apply();
    _applyRefresh();
    applySystemBars();
  }

  /// Applies [fullScreen] to the window.
  static void applySystemBars() {
    try {
      SystemChrome.setEnabledSystemUIMode(
          fullScreen.value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    } catch (_) {}
  }

  static bool get _wantHighRefresh => highRefresh.value || effective == PerfMode.boost;

  static Future<void> _applyRefresh() async {
    try {
      await _display.invokeMethod<bool>('setHighRefreshRate', {'on': _wantHighRefresh});
    } catch (_) {}
  }

  /// Decoded-image memory, by mode. Tuned down from 60 / 120 / 220 MB after
  /// on-device testing showed the store was a low-memory-kill candidate under
  /// system-wide pressure. The image disk cache and list extents were lowered
  /// with this; Boost still keeps noticeably more than the default.
  static void apply() {
    try {
      final ic = PaintingBinding.instance.imageCache;
      switch (effective) {
        case PerfMode.lite:
          ic.maximumSizeBytes = 40 << 20;
          ic.maximumSize = 400;
        case PerfMode.boost:
          ic.maximumSizeBytes = 120 << 20;
          ic.maximumSize = 1000;
        default:
          ic.maximumSizeBytes = 72 << 20;
          ic.maximumSize = 650;
      }
    } catch (_) {}
  }

  /// How far lists may paint beyond the viewport. Large extents keep hundreds
  /// of offscreen tiles (and their decoded icons) alive, which was a major
  /// contributor to the app's ~300 MB footprint. Scale the old values by mode.
  static double listExtent(double normal) {
    switch (effective) {
      case PerfMode.lite:
        return (normal * 0.35).roundToDouble();
      case PerfMode.boost:
        return (normal * 0.8).roundToDouble();
      default:
        return (normal * 0.5).roundToDouble();
    }
  }

  static Future<void> setMode(PerfMode m) async {
    mode.value = m;
    apply();
    _applyRefresh();
    (await SharedPreferences.getInstance()).setString('perf_mode', m.name);
  }

  static Future<void> setNoAnim(bool v) async {
    noAnim.value = v;
    (await SharedPreferences.getInstance()).setBool('perf_no_anim', v);
  }

  static Future<void> setHighRefresh(bool v) async {
    highRefresh.value = v;
    _applyRefresh();
    (await SharedPreferences.getInstance()).setBool('perf_high_refresh', v);
  }

  static Future<void> setFullScreen(bool v) async {
    fullScreen.value = v;
    applySystemBars();
    (await SharedPreferences.getInstance()).setBool('perf_full_screen', v);
  }

  static Future<void> setHaptics(bool v) async {
    haptics.value = v;
    (await SharedPreferences.getInstance()).setBool('perf_haptics', v);
  }

  /// Tick used for taps; silent when haptics are off.
  static void tick() {
    if (haptics.value) HapticFeedback.selectionClick();
  }
}
