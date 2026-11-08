import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/app_prefs.dart';

/// Saved theme key read once in `main()`: system | light | dark | amoled.
final initialThemeKeyProvider = Provider<String>((ref) => 'light');

class ThemeKeyNotifier extends Notifier<String> {
  @override
  String build() => ref.read(initialThemeKeyProvider);

  Future<void> setTheme(String key) async {
    state = key;
    await AppPrefs.instance.setThemeMode(key);
  }
}

final themeKeyProvider =
    NotifierProvider<ThemeKeyNotifier, String>(ThemeKeyNotifier.new);

/// Flutter [ThemeMode] derived from the saved key.
final themeModeProvider = Provider<ThemeMode>((ref) {
  return AppPrefs.instance.materialThemeMode(ref.watch(themeKeyProvider));
});
