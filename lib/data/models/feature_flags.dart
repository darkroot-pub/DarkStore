import 'package:flutter/foundation.dart';

/// Switches the admin panel can flip without a new app build (`app_config` row
/// `featureFlags`). A missing value means ON, so an empty or unreadable config never
/// turns anything off.
@immutable
class FeatureFlags {
  final bool submit; // sending new apps / updates for review
  final bool chat; // the Chat tab
  final bool reviews; // writing app reviews
  final String offMessage; // shown in place of a switched-off feature

  /// Gradual rollout: share of people (0-100) who get each feature while it is ON.
  final Map<String, int> rollout;

  const FeatureFlags({
    this.submit = true,
    this.chat = true,
    this.reviews = true,
    this.offMessage = '',
    this.rollout = const {},
  });

  /// Same person always lands in the same bucket 0-99 (FNV-1a over the user id), so a
  /// 20% rollout reaches the same 20% every time and grows when the admin raises it.
  static int bucket(String? uid) {
    var h = 0x811C9DC5;
    for (final c in (uid ?? '').codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h % 100;
  }

  /// Is [feature] (`submit`, `chat`, `reviews`) available to this person?
  bool allows(String feature, String? uid) {
    final on = feature == 'submit' ? submit : feature == 'chat' ? chat : feature == 'reviews' ? reviews : true;
    if (!on) return false;
    final pct = rollout[feature] ?? 100;
    return pct >= 100 || bucket(uid) < pct;
  }

  static bool _b(dynamic v) {
    if (v == null) return true;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    return !(t == 'false' || t == '0');
  }

  factory FeatureFlags.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const FeatureFlags();
    return FeatureFlags(
      submit: _b(m['submit']),
      chat: _b(m['chat']),
      reviews: _b(m['reviews']),
      offMessage: '${m['offMessage'] ?? ''}'.trim(),
      rollout: {
        for (final k in const ['submit', 'chat', 'reviews'])
          if (m['${k}Pct'] != null) k: (int.tryParse('${m['${k}Pct']}') ?? 100).clamp(0, 100).toInt(),
      },
    );
  }
}
