import 'package:flutter/foundation.dart';

@immutable
class FaqItem {
  final String q;
  final String a;
  const FaqItem(this.q, this.a);
}

/// Help-centre questions written in the admin panel (`app_config` row `faqConfig`,
/// `items: [{q, a, visible}]`). Hidden or half-empty items are dropped here.
@immutable
class FaqConfig {
  final List<FaqItem> items;
  const FaqConfig([this.items = const []]);

  factory FaqConfig.fromMap(Map<dynamic, dynamic> m) {
    final raw = m['items'];
    if (raw is! List) return const FaqConfig();
    final out = <FaqItem>[];
    for (final x in raw) {
      if (x is! Map) continue;
      final q = '${x['q'] ?? ''}'.trim();
      final a = '${x['a'] ?? ''}'.trim();
      final vis = x['visible'];
      if (q.isEmpty || a.isEmpty || vis == false || '$vis' == 'false') continue;
      out.add(FaqItem(q, a));
    }
    return FaqConfig(out);
  }
}
