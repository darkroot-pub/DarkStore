import 'package:flutter/foundation.dart';

/// Review rules and switches (`app_config` row `reviewConfig`, admin panel -> Reviews).
/// The database enforces the length rules, replies, voting and reports; the app uses the same
/// values to hide buttons that are switched off and to give a friendly message first.
@immutable
class ReviewConfig {
  final bool enabled; // false = nobody can write new reviews (existing ones stay visible)
  final bool requireText; // a rating alone is not enough
  final int minLength; // 0 = no minimum (only checked when text is written)
  final int maxLength; // 0 = no maximum
  final bool allowHelpful; // "Helpful" votes
  final bool allowReplies; // developers can answer reviews
  final bool allowReports; // people can report a review
  final bool showVerified; // "Installed" badge on reviews written with the app installed
  final bool requireInstalled; // only people who installed the app may review it
  final String defaultSort; // helpful | newest | highest | lowest

  const ReviewConfig({
    this.enabled = true,
    this.requireText = false,
    this.minLength = 0,
    this.maxLength = 600,
    this.allowHelpful = true,
    this.allowReplies = true,
    this.allowReports = true,
    this.showVerified = true,
    this.requireInstalled = false,
    this.defaultSort = 'helpful',
  });

  static bool _b(dynamic v, bool d) {
    if (v == null) return d;
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    if (t == 'true' || t == '1') return true;
    if (t == 'false' || t == '0') return false;
    return d;
  }

  static int _i(dynamic v, int d, int lo, int hi) {
    final n = v is num ? v.toInt() : int.tryParse('$v');
    return n == null ? d : n.clamp(lo, hi).toInt();
  }

  factory ReviewConfig.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const ReviewConfig();
    const d = ReviewConfig();
    final sort = '${m['defaultSort'] ?? ''}'.toLowerCase();
    return ReviewConfig(
      enabled: _b(m['enabled'], d.enabled),
      requireText: _b(m['requireText'], d.requireText),
      minLength: _i(m['minLength'], d.minLength, 0, 500),
      maxLength: _i(m['maxLength'], d.maxLength, 0, 2000),
      allowHelpful: _b(m['allowHelpful'], d.allowHelpful),
      allowReplies: _b(m['allowReplies'], d.allowReplies),
      allowReports: _b(m['allowReports'], d.allowReports),
      showVerified: _b(m['showVerified'], d.showVerified),
      requireInstalled: _b(m['requireInstalled'], d.requireInstalled),
      defaultSort: const ['helpful', 'newest', 'highest', 'lowest'].contains(sort) ? sort : d.defaultSort,
    );
  }
}
