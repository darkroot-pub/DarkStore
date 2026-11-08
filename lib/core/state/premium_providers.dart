import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/providers.dart';

/// Premium accent chosen by the member (Kotlin pref `premium_theme_color`).
const List<List<Object>> kPremiumThemes = [
  ['blue', 'Premium Blue', 0xFF2563EB],
  ['gold', 'Amber Gold', 0xFFFBBF24],
  ['purple', 'Cosmic Purple', 0xFFA78BFA],
  ['cyan', 'Holo Cyan', 0xFF22D3EE],
  ['green', 'Matrix Green', 0xFF34D399],
  ['rose', 'Ruby Rose', 0xFFF472B6],
];

/// Default accent for Premium members.
const String kDefaultPremiumTheme = 'blue';

/// A member-made colour is stored as `custom:AARRGGBB`.
const String kCustomPrefix = 'custom:';

String customThemeId(Color c) =>
    '$kCustomPrefix${c.value.toRadixString(16).padLeft(8, '0')}';

/// Value read once in `main()` so the first frame already has the accent.
final initialPremiumThemeProvider =
    Provider<String>((ref) => kDefaultPremiumTheme);

class PremiumThemeNotifier extends Notifier<String> {
  static const prefKey = 'premium_theme_color';

  @override
  String build() => ref.read(initialPremiumThemeProvider);

  Future<void> setTheme(String id) async {
    state = id;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(prefKey, id);
    } catch (_) {}
  }

  static Future<String> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString(prefKey) ?? kDefaultPremiumTheme;
    } catch (_) {
      return kDefaultPremiumTheme;
    }
  }
}

final premiumThemeProvider =
    NotifierProvider<PremiumThemeNotifier, String>(PremiumThemeNotifier.new);

/// True for Premium members and for admin accounts (always Premium).
final isPremiumProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.isAnonymous) return false;
  final p = ref.watch(userProfileProvider(user.uid)).valueOrNull;
  return p != null && (p.isPremiumMember || p.isAdmin);
});

/// uids of Premium members (badge + highlighted reviews + chat indicator).
final premiumUidsProvider = Provider<Set<String>>((ref) {
  final premium = ref.watch(premiumUsersProvider).valueOrNull ?? const [];
  return {
    for (final u in premium) u.uid,
    ...ref.watch(adminUidsProvider), // admins are always Premium
  };
});

/// Apps pre-registered on this device (Kotlin `preregistered_app_ids`).
class PreRegisteredNotifier extends Notifier<Set<String>> {
  static const _key = 'preregistered_app_ids';

  @override
  Set<String> build() {
    _load();
    return <String>{};
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key) ?? '';
      state = {...state, ...raw.split(',').where((e) => e.isNotEmpty)};
    } catch (_) {}
  }

  Future<void> add(String appId) async {
    state = {...state, appId};
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, state.join(','));
    } catch (_) {}
  }
}

final preRegisteredProvider =
    NotifierProvider<PreRegisteredNotifier, Set<String>>(
        PreRegisteredNotifier.new);
