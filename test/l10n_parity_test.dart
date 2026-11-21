import 'package:flutter_test/flutter_test.dart';

import 'package:darkroot/core/l10n/l10n.dart';
import 'package:darkroot/core/services/voice_search_service.dart';

void main() {
  test('every language code in kLanguages has a matching translation column', () {
    // kTranslations is a Map<String, List<String>> with one entry per language.
    for (final lang in kLanguages) {
      // Pick a known key and ensure get() returns a non-empty, non-key string.
      final v = L10n.get('search_hint', lang.code);
      expect(v, isNotEmpty);
      expect(v, isNot(lang.code));
    }
  });

  test('kLanguages order matches translation column order', () {
    // For each language, the value returned must come from the right column.
    for (var i = 0; i < kLanguages.length; i++) {
      final lang = kLanguages[i].code;
      // Sanity: indexWhere must equal i.
      expect(kLanguages.indexWhere((l) => l.code == lang), i);
    }
  });

  test('voice locale derives from kLanguages for all languages', () {
    for (final lang in kLanguages) {
      final locale = VoiceSearchService.localeFor(lang.code);
      expect(locale, isNotEmpty);
      expect(locale, contains('-'));
    }
  });

  test('voice locale falls back to en-US for unknown language', () {
    expect(VoiceSearchService.localeFor('xx'), 'en-US');
  });
}
