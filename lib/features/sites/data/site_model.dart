/// Categories offered when sharing a website ("All" is only a filter).
const kSiteCategories = <String>[
  'Portfolio',
  'Tools',
  'Games',
  'Blog',
  'Business',
  'Education',
  'Other',
];

/// A website shared by a user (table `sites`). Only the link is stored: the site stays on its own hosting.
class SiteModel {
  final String id;
  final String ownerUid;
  final String title;
  final String url;
  final String description;
  final String category;
  final String thumbnail;

  /// `live` or `suspended` (suspended = hidden from everyone but its owner).
  final String status;
  final String suspensionReason;
  final int likeCount;
  final int viewCount;
  final int openCount;
  final DateTime? createdAt;

  const SiteModel({
    required this.id,
    required this.ownerUid,
    required this.title,
    required this.url,
    this.description = '',
    this.category = 'Other',
    this.thumbnail = '',
    this.status = 'live',
    this.suspensionReason = '',
    this.likeCount = 0,
    this.viewCount = 0,
    this.openCount = 0,
    this.createdAt,
  });

  bool get isLive => status == 'live';

  /// "www.example.com" -> "example.com" (what people should check before they trust a link).
  String get host {
    final h = Uri.tryParse(url)?.host ?? '';
    return h.startsWith('www.') ? h.substring(4) : h;
  }

  /// The site's own favicon, loaded straight from the site (no third-party service sees what people browse).
  String get faviconUrl {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return '';
    return 'https://${u.host}/favicon.ico';
  }

  SiteModel copyWith({int? likeCount}) => SiteModel(
        id: id,
        ownerUid: ownerUid,
        title: title,
        url: url,
        description: description,
        category: category,
        thumbnail: thumbnail,
        status: status,
        suspensionReason: suspensionReason,
        likeCount: likeCount ?? this.likeCount,
        viewCount: viewCount,
        openCount: openCount,
        createdAt: createdAt,
      );

  factory SiteModel.fromRow(Map<String, dynamic> r) {
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    String s(dynamic v) => v?.toString() ?? '';
    return SiteModel(
      id: s(r['id']),
      ownerUid: s(r['owner_uid']),
      title: s(r['title']),
      url: s(r['url']),
      description: s(r['description']),
      category: s(r['category']).isEmpty ? 'Other' : s(r['category']),
      thumbnail: s(r['thumbnail']),
      status: s(r['status']).isEmpty ? 'live' : s(r['status']),
      suspensionReason: s(r['suspension_reason']),
      likeCount: n(r['like_count']),
      viewCount: n(r['view_count']),
      openCount: n(r['open_count']),
      createdAt: DateTime.tryParse(s(r['created_at']))?.toLocal(),
    );
  }
}

/// Turns what a person typed into the https link we store, or null when it cannot be a public website.
/// "example.com/me" -> "https://example.com/me"; "http://" is upgraded; other schemes are refused.
String? normalizeSiteUrl(String input) {
  var t = input.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  if (t.startsWith('http://')) t = 'https://${t.substring(7)}';
  if (!t.contains('://')) t = 'https://$t';
  if (!t.startsWith('https://')) return null;
  final u = Uri.tryParse(t);
  if (u == null || u.host.isEmpty || !u.host.contains('.') || u.userInfo.isNotEmpty) return null;
  if (!RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$').hasMatch(u.host)) return null;
  if (t.length > 300) return null;
  return t;
}
