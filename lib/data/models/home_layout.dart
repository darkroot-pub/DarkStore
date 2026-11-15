import 'package:flutter/foundation.dart';

/// Which shelves Home shows (`app_config` row `homeLayout`, admin panel -> Home layout).
/// A missing value means "shown", so an empty config changes nothing.
@immutable
class HomeLayout {
  static const keys = ['collections', 'saved', 'newArrivals', 'recommended', 'popular', 'upcoming', 'free'];

  final Map<String, bool> shown;
  final Map<String, String> titles; // optional custom shelf titles

  const HomeLayout({this.shown = const {}, this.titles = const {}});

  bool show(String key) => shown[key] ?? true;

  /// The admin's title for [key], or [fallback] (the translated default).
  String title(String key, String fallback) {
    final t = titles[key];
    return (t == null || t.isEmpty) ? fallback : t;
  }

  factory HomeLayout.fromMap(Map<dynamic, dynamic> m) {
    if (m.isEmpty) return const HomeLayout();
    bool? b(dynamic v) {
      if (v == null) return null;
      if (v is bool) return v;
      final t = '$v'.toLowerCase();
      return t == 'false' || t == '0' ? false : (t == 'true' || t == '1' ? true : null);
    }

    return HomeLayout(
      shown: {
        for (final k in keys)
          if (b(m['show_$k']) != null) k: b(m['show_$k'])!,
      },
      titles: {
        for (final k in keys)
          if ('${m['title_$k'] ?? ''}'.trim().isNotEmpty) k: '${m['title_$k']}'.trim(),
      },
    );
  }
}
