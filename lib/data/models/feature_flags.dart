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

  const FeatureFlags({
    this.submit = true,
    this.chat = true,
    this.reviews = true,
    this.offMessage = '',
  });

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
    );
  }
}
