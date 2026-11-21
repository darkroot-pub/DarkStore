import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// First-run onboarding flag.
///
/// The value is a plain [ValueNotifier] (not a Riverpod provider) because the
/// GoRouter redirect is synchronous and has no `ref`. It is loaded during boot,
/// before the router is built, so there is no flash of the wrong page.
class OnboardingGate {
  OnboardingGate._();

  static const prefKey = 'pref_onboarding_done';

  /// Defaults to `true` so a preferences failure can never trap the user in
  /// onboarding. [load] sets it to `false` on a real first run.
  static final ValueNotifier<bool> completed = ValueNotifier<bool>(true);

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      completed.value = p.getBool(prefKey) ?? false;
    } catch (_) {
      // Fail open: keep the default `true`.
    }
  }

  static Future<void> finish() async {
    completed.value = true;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(prefKey, true);
    } catch (_) {}
  }

  /// Debug/testing helper: show the guide again on the next start.
  static Future<void> reset() async {
    completed.value = false;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(prefKey, false);
    } catch (_) {}
  }
}
