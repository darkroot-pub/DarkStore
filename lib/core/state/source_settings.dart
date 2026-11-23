import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/orion/orion_catalog.dart';

/// Which open-source catalogues the person wants in the store.
///  * Orion Store data ("Open source"): ON by default, can be switched off.
///  * F-Droid / IzzyOnDroid: OFF by default (it is a big index and slows low-end phones);
///    nothing is downloaded or read until the person turns it on.
/// Read anywhere through the static getters (the worker isolate gets the values as arguments).
class SourceSettings {
  SourceSettings._();

  static final ValueNotifier<bool> orion = ValueNotifier(true);
  static final ValueNotifier<bool> fdroid = ValueNotifier(false);
  static bool _loaded = false;

  static Future<String> load() async {
    if (_loaded) return '';
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      orion.value = p.getBool('src_orion') ?? true;
      fdroid.value = p.getBool('src_fdroid') ?? false;
      OrionCatalog.persistEnabled = orion.value;
    } catch (_) {}
    return '';
  }

  static Future<void> setOrion(bool v) async {
    orion.value = v;
    OrionCatalog.persistEnabled = v;
    try {
      await (await SharedPreferences.getInstance()).setBool('src_orion', v);
    } catch (_) {}
  }

  static Future<void> setFdroid(bool v) async {
    fdroid.value = v;
    try {
      await (await SharedPreferences.getInstance()).setBool('src_fdroid', v);
    } catch (_) {}
  }
}

/// Riverpod views of the two switches (providers watch these, so a change rebuilds only what needs it).
final orionEnabledProvider = StateProvider<bool>((ref) => SourceSettings.orion.value);
final fdroidEnabledProvider = StateProvider<bool>((ref) => SourceSettings.fdroid.value);

/// A source section on Home. [code] is the worker's source id:
/// -1 = all sources, 0 = DarkStore, 1 = Orion, 2 = F-Droid.
enum HomeSource { all, darkstore, orion, fdroid }

extension HomeSourceX on HomeSource {
  int get code => switch (this) {
        HomeSource.all => -1,
        HomeSource.darkstore => 0,
        HomeSource.orion => 1,
        HomeSource.fdroid => 2,
      };

  String get label => switch (this) {
        HomeSource.all => 'All',
        HomeSource.darkstore => 'DarkStore',
        HomeSource.orion => 'Orion',
        HomeSource.fdroid => 'F-Droid',
      };

  bool get isStore => this == HomeSource.all || this == HomeSource.darkstore;
  bool get isOrion => this == HomeSource.all || this == HomeSource.orion;
  bool get isFdroid => this == HomeSource.all || this == HomeSource.fdroid;
}
