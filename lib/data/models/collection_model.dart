/// Admin-curated list of apps shown as a card on the Apps tab:
/// RTDB `collections/{id}` (titles/subtitles also in Nepali and Hindi).
class CollectionModel {
  final String id;
  final String title;
  final String titleNe;
  final String titleHi;
  final String subtitle;
  final String subtitleNe;
  final String subtitleHi;
  final String color; // #RRGGBB
  final String imageUrl;
  final List<String> appIds;
  final int order;
  final int createdAt;
  final bool isActive;

  const CollectionModel({
    required this.id,
    this.title = '',
    this.titleNe = '',
    this.titleHi = '',
    this.subtitle = '',
    this.subtitleNe = '',
    this.subtitleHi = '',
    this.color = '#10B981',
    this.imageUrl = '',
    this.appIds = const [],
    this.order = 0,
    this.createdAt = 0,
    this.isActive = true,
  });

  /// Backwards compatible alias used by older call sites.
  String get description => subtitle;

  String titleFor(String lang) {
    switch (lang) {
      case 'ne':
        return titleNe.trim().isEmpty ? title : titleNe;
      case 'hi':
        return titleHi.trim().isEmpty ? title : titleHi;
      default:
        return title;
    }
  }

  String subtitleFor(String lang) {
    switch (lang) {
      case 'ne':
        return subtitleNe.trim().isEmpty ? subtitle : subtitleNe;
      case 'hi':
        return subtitleHi.trim().isEmpty ? subtitle : subtitleHi;
      default:
        return subtitle;
    }
  }

  factory CollectionModel.fromMap(String id, Map<dynamic, dynamic> map) {
    bool pb(dynamic v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      return v?.toString().toLowerCase() == 'true';
    }

    int pi(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? 0;
    }

    String s(dynamic v) => v?.toString() ?? '';

    // RTDB returns a list for keys 0..n but a map when there are gaps.
    final raw = map['appIds'] ?? map['apps'];
    final ids = <String>[];
    if (raw is List) {
      for (final e in raw) {
        final t = '$e';
        if (e != null && t.isNotEmpty && t != 'null') ids.add(t);
      }
    } else if (raw is Map) {
      raw.forEach((k, v) {
        final t = '$v';
        if (v != null && t.isNotEmpty && t != 'null' && t != 'true') {
          ids.add(t);
        } else if (v == true) {
          ids.add('$k');
        }
      });
    } else if (raw is String && raw.isNotEmpty) {
      ids.addAll(raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty));
    }

    final color = s(map['color']).trim();
    return CollectionModel(
      id: id,
      title: s(map['title']).isNotEmpty ? s(map['title']) : s(map['name']),
      titleNe: s(map['titleNe']),
      titleHi: s(map['titleHi']),
      subtitle: s(map['subtitle']).isNotEmpty
          ? s(map['subtitle'])
          : s(map['description']),
      subtitleNe: s(map['subtitleNe']),
      subtitleHi: s(map['subtitleHi']),
      color: color.isEmpty ? '#10B981' : color,
      imageUrl: s(map['imageUrl']).isNotEmpty ? s(map['imageUrl']) : s(map['image']),
      appIds: ids,
      order: pi(map['order']),
      createdAt: pi(map['createdAt']),
      isActive: map['isActive'] == null ? true : pb(map['isActive']),
    );
  }
}
