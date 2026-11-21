import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'translations.dart';

/// One selectable app language.
class AppLanguage {
  final String code;
  final String nativeName;
  final String englishName;
  /// Speech-recognition locale for this language (used by VoiceSearchService).
  final String speechLocale;
  const AppLanguage(this.code, this.nativeName, this.englishName,
      {this.speechLocale = 'en-US'});
}

/// Single source of truth for the language list. Adding a language means
/// adding ONE row here; the translation index and the speech locale derive
/// from it (see L10n.get and VoiceSearchService.localeFor).
const List<AppLanguage> kLanguages = [
  AppLanguage('en', 'English', 'English', speechLocale: 'en-US'),
  AppLanguage('ne', 'नेपाली', 'Nepali', speechLocale: 'ne-NP'),
  AppLanguage('hi', 'हिन्दी', 'Hindi', speechLocale: 'hi-IN'),
  AppLanguage('de', 'Deutsch', 'German', speechLocale: 'de-DE'),
  AppLanguage('bn', 'বাংলা', 'Bengali', speechLocale: 'bn-BD'),
  AppLanguage('ja', '日本語', 'Japanese', speechLocale: 'ja-JP'),
  AppLanguage('ru', 'Русский', 'Russian', speechLocale: 'ru-RU'),
];

/// Translation lookup. Mirrors the Kotlin `L10n.get` behaviour:
/// unknown key -> the key itself, empty translation -> English.
class L10n {
  L10n._();

  static const String prefKey = 'app_language';

  /// Current language for code that has no `ref` (kept in sync by the notifier).
  static String current = 'en';

  static String get(String key, String lang) {
    final row = kTranslations[key];
    if (row == null || row.isEmpty) return key;
    // Derive the column index from kLanguages so the list order and the
    // translation table can never drift apart.
    final idx = kLanguages.indexWhere((l) => l.code == lang);
    final i = idx < 0 ? 0 : idx;
    final v = i < row.length ? row[i] : '';
    return v.trim().isEmpty ? row[0] : v;
  }

  /// Replaces `%s` / `%d` placeholders in order.
  static String format(String template, List<Object> args) {
    var i = 0;
    return template.replaceAllMapped(RegExp(r'%[sd]'), (m) {
      if (i >= args.length) return m.group(0)!;
      return '${args[i++]}';
    });
  }

  static Future<String> loadSavedLanguage() async {
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getString(prefKey) ?? 'en';
      current = kLanguages.any((l) => l.code == v) ? v : 'en';
      return current;
    } catch (_) {
      return 'en';
    }
  }
}

/// Translate without a `ref` (language changes still need the screen to watch
/// [languageProvider], e.g. through `ref.tr`).
String tr(String key) => L10n.get(key, L10n.current);

/// Value read once in `main()` so the first frame already has the saved language.
final initialLanguageProvider = Provider<String>((ref) => 'en');

class LanguageNotifier extends Notifier<String> {
  @override
  String build() => ref.read(initialLanguageProvider);

  Future<void> setLanguage(String code) async {
    if (!kLanguages.any((l) => l.code == code)) return;
    state = code;
    L10n.current = code;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(L10n.prefKey, code);
    } catch (_) {}
  }
}

final languageProvider =
    NotifierProvider<LanguageNotifier, String>(LanguageNotifier.new);

/// `ref.tr('key')` inside any ConsumerWidget / ConsumerState build().
extension TranslateRef on WidgetRef {
  String tr(String key, [List<Object> args = const []]) {
    final lang = watch(languageProvider);
    final s = L10n.get(key, lang);
    return args.isEmpty ? s : L10n.format(s, args);
  }
}
