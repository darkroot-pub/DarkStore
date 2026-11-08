/// Admin-controlled launch event popup (`eventConfig` in RTDB).
///
/// ```
/// eventConfig: {
///   enabled: true,            // master switch
///   id: "halloween-2026",     // change it to show the popup again
///   title, message,
///   mediaType: "image" | "video" | "none",
///   mediaUrl: "https://…",    // image link, YouTube link or .mp4
///   buttonText: "Open",
///   targetType: "app" | "link" | "none",
///   targetValue: "<appId>" | "https://…",
///   startAt: 0, endAt: 0,     // epoch ms, 0 = no limit
///   showOnce: true            // only once per device per id
/// }
/// ```
class EventConfig {
  final bool enabled;
  final String id;
  final String title;
  final String message;
  final String mediaType;
  final String mediaUrl;
  final String buttonText;
  final String targetType;
  final String targetValue;
  final int startAt;
  final int endAt;
  final bool showOnce;

  const EventConfig({
    this.enabled = false,
    this.id = '',
    this.title = '',
    this.message = '',
    this.mediaType = 'none',
    this.mediaUrl = '',
    this.buttonText = '',
    this.targetType = 'none',
    this.targetValue = '',
    this.startAt = 0,
    this.endAt = 0,
    this.showOnce = true,
  });

  factory EventConfig.fromMap(Map<dynamic, dynamic> m) {
    bool b(dynamic v, bool d) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) return v.toLowerCase() == 'true';
      return d;
    }

    int i(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    String s(String k) => m[k]?.toString().trim() ?? '';
    return EventConfig(
      enabled: b(m['enabled'], false),
      id: s('id'),
      title: s('title'),
      message: s('message'),
      mediaType: s('mediaType').isEmpty ? 'none' : s('mediaType').toLowerCase(),
      mediaUrl: s('mediaUrl'),
      buttonText: s('buttonText'),
      targetType: s('targetType').isEmpty ? 'none' : s('targetType').toLowerCase(),
      targetValue: s('targetValue'),
      startAt: i(m['startAt']),
      endAt: i(m['endAt']),
      showOnce: b(m['showOnce'], true),
    );
  }

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'id': id,
        'title': title,
        'message': message,
        'mediaType': mediaType,
        'mediaUrl': mediaUrl,
        'buttonText': buttonText,
        'targetType': targetType,
        'targetValue': targetValue,
        'startAt': startAt,
        'endAt': endAt,
        'showOnce': showOnce,
      };

  bool get hasContent =>
      title.isNotEmpty || message.isNotEmpty || mediaUrl.isNotEmpty;

  /// True when the event is switched on and "now" is inside its window.
  bool isOpen([DateTime? now]) {
    if (!enabled || !hasContent) return false;
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (startAt > 0 && t < startAt) return false;
    if (endAt > 0 && t > endAt) return false;
    return true;
  }
}
