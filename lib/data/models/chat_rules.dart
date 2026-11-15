import 'package:flutter/foundation.dart';

/// Chat limits the admin sets (`app_config` row `chatRules`, admin panel -> Chat rules).
/// The database enforces all of them; the app only uses [maxLength] to stop typing early.
@immutable
class ChatRules {
  final bool enabled;
  final int maxLength; // 0 = no limit
  final int slowModeSeconds; // 0 = off
  final bool blockLinks;

  const ChatRules({this.enabled = true, this.maxLength = 0, this.slowModeSeconds = 0, this.blockLinks = false});

  factory ChatRules.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const ChatRules();
    int i(dynamic v) => (v is num ? v.toInt() : int.tryParse('$v') ?? 0).clamp(0, 100000).toInt();
    final off = '${m['enabled']}'.toLowerCase() == 'false';
    return ChatRules(
      enabled: !off,
      maxLength: i(m['maxLength']),
      slowModeSeconds: i(m['slowModeSeconds']),
      blockLinks: '${m['blockLinks']}'.toLowerCase() == 'true',
    );
  }
}
