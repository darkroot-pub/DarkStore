class BannerModel {
  final String id;
  final String imageUrl;
  final String title;
  final String subtitle;
  final String buttonText;
  final String targetType;
  final String targetValue;
  final bool isActive;
  final int order;
  final int createdAt;

  /// When the banner stops showing (ms since epoch). 0 = never. Auction banners always have one.
  final int endsAt;

  const BannerModel({
    required this.id,
    this.imageUrl = '',
    this.title = '',
    this.subtitle = '',
    this.buttonText = '',
    this.targetType = 'none',
    this.targetValue = '',
    this.isActive = true,
    this.order = 0,
    this.createdAt = 0,
    this.endsAt = 0,
  });

  static bool _toBool(dynamic v, {bool fallback = false}) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
    }
    return fallback;
  }

  factory BannerModel.fromMap(String id, Map<dynamic, dynamic> map) {
    return BannerModel(
      id: id,
      imageUrl: (map['imageUrl'] ?? map['image_url'] ?? '').toString().trim(),
      title: map['title']?.toString() ?? '',
      subtitle: map['subtitle']?.toString() ?? '',
      buttonText: map['buttonText']?.toString() ?? '',
      targetType: map['targetType']?.toString() ?? 'none',
      targetValue: map['targetValue']?.toString() ?? '',
      isActive: _toBool(map['isActive'], fallback: true),
      order: (map['order'] is int)
          ? map['order'] as int
          : int.tryParse('${map['order']}') ?? 0,
      createdAt: (map['createdAt'] is int)
          ? map['createdAt'] as int
          : int.tryParse('${map['createdAt']}') ?? 0,
      endsAt: (map['endsAt'] is int)
          ? map['endsAt'] as int
          : int.tryParse('${map['endsAt']}') ?? 0,
    );
  }
}
