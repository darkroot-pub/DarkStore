import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// Voice search through the phone's own speech recogniser (no extra plugin).
class VoiceSearchService {
  VoiceSearchService._();
  static const _ch = MethodChannel('com.darkstore.darkroot/voice');

  /// Derived from kLanguages so the list order and speech locales can never
  /// drift apart (single source of truth).
  static String localeFor(String lang) =>
      kLanguages.firstWhere((l) => l.code == lang,
          orElse: () => kLanguages.first).speechLocale;

  /// Opens the system voice dialog. Returns the spoken text, or null when the
  /// user cancelled / nothing was understood. Throws [PlatformException] when
  /// no recogniser exists on the device.
  static Future<String?> listen({
    required String lang,
    required String prompt,
  }) async {
    final r = await _ch.invokeMethod<String>('listen', {
      'lang': localeFor(lang),
      'prompt': prompt,
    });
    final t = r?.trim() ?? '';
    return t.isEmpty ? null : t;
  }
}
