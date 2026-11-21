import 'package:flutter/services.dart';

/// Voice search through the phone's own speech recogniser (no extra plugin).
class VoiceSearchService {
  VoiceSearchService._();
  static const _ch = MethodChannel('com.darkstore.darkroot/voice');

  static String localeFor(String lang) => switch (lang) {
        'ne' => 'ne-NP',
        'hi' => 'hi-IN',
        'de' => 'de-DE',
        'bn' => 'bn-BD',
        'ja' => 'ja-JP',
        'ru' => 'ru-RU',
        _ => 'en-US',
      };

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
