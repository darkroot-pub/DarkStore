import 'package:equatable/equatable.dart';
import '../../core/utils/image_url.dart';

class AppModel extends Equatable {
  final String id;
  final String name;
  final String packageName;
  final String description;
  final String developer;
  final String category;
  final String version;
  final int versionCode;
  final String size;
  final String logo;
  final List<String> screenshots;
  final String apkUrl;
  final String videoUrl;
  final String changelog;
  final double rating;
  final bool isApproved;
  final bool isFeatured;
  final bool isPopular;
  final bool isPremium;
  final bool isRecent;
  final bool isSuspended;
  final bool isUpcoming;
  final String expectedRelease;
  final bool isOnHold;
  final String holdReason;
  final int holdAt;
  final bool hasAds;
  final String price;
  final String submittedBy;
  /// Firebase uid of the developer account that owns the app ('' for F-Droid apps).
  final String ownerUid;
  final String suspensionReason;
  final String reportsJson;
  final String versionHistoryJson;

  /// When the app was added to the store (ms since epoch, 0 = unknown).
  final int addedAt;

  /// People who downloaded it (counted once per person; see record_app_download).
  final int downloads;

  /// Admin switch for this one app: false hides the download number on its page.
  final bool showDownloads;

  const AppModel({
    required this.id,
    required this.name,
    required this.packageName,
    this.description = '',
    this.developer = '',
    this.category = 'Other',
    this.version = '1.0',
    this.versionCode = 1,
    this.size = '',
    this.logo = '',
    this.screenshots = const [],
    this.apkUrl = '',
    this.videoUrl = '',
    this.changelog = '',
    this.rating = 0.0,
    this.isApproved = false,
    this.isFeatured = false,
    this.isPopular = false,
    this.isPremium = false,
    this.isRecent = false,
    this.isSuspended = false,
    this.isUpcoming = false,
    this.expectedRelease = '',
    this.isOnHold = false,
    this.holdReason = '',
    this.holdAt = 0,
    this.hasAds = false,
    this.price = '',
    this.submittedBy = '',
    this.ownerUid = '',
    this.suspensionReason = '',
    this.reportsJson = '',
    this.versionHistoryJson = '',
    this.addedAt = 0,
    this.downloads = 0,
    this.showDownloads = true,
  });

  /// "18" / "18.5" / "18 MB" -> "18 MB"; empty stays empty.
  String get sizeLabel {
    final t = size.trim();
    if (t.isEmpty) return '';
    return RegExp(r'[A-Za-z]').hasMatch(t) ? t : '$t MB';
  }

  /// Comes from the public F-Droid catalogue (not from DarkStore's database).
  bool get isFdroid => id.startsWith('fdroid_');

  /// Comes from the public Orion Store catalog (RookieEnough/Orion-Data).
  bool get isOrion => id.startsWith('orion_');

  /// True when [apkUrl] looks like a real APK file URL (not a releases page).
  bool get isDirectApk {
    final u = apkUrl.trim().toLowerCase();
    if (u.isEmpty) return false;
    final path = u.split('?').first;
    if (path.endsWith('.apk')) return true;
    // Known direct hosts / CDN patterns that serve APKs without .apk in path
    if (u.contains('github.com/') && u.contains('/releases/download/')) return true;
    if (u.contains('objects.githubusercontent.com/')) return true;
    if (u.contains('mediafire.com/')) return true;
    if (u.contains('drive.google.com/') && u.contains('export=download')) return true;
    return false;
  }

  /// Orion / catalog apps whose only link is a releases page or website —
  /// open in browser instead of trying an in-app APK download.
  bool get prefersExternalOpen {
    if (apkUrl.trim().isEmpty) return false;
    final u0 = apkUrl.toLowerCase();
    if (isDirectApk) return false;
    // Orion apps whose link is a GitHub/GitLab/Codeberg releases page are
    // resolved to the real APK inside the store (see OrionService).
    if (isOrion && u0.contains('/releases')) return false;
    // Releases pages, repo roots, GitLab/GitHub project pages
    final u = apkUrl.toLowerCase();
    if (u.contains('/releases') || u.contains('gitlab.com') || u.contains('github.com')) {
      return true;
    }
    // Catalogs that only give '#' mapped to a page
    if (isOrion && !isDirectApk) return true;
    return false;
  }

  /// Same app with a different average rating.
  AppModel withRating(double r) => AppModel(
        id: id,
        name: name,
        packageName: packageName,
        description: description,
        developer: developer,
        category: category,
        version: version,
        versionCode: versionCode,
        size: size,
        logo: logo,
        screenshots: screenshots,
        apkUrl: apkUrl,
        videoUrl: videoUrl,
        changelog: changelog,
        rating: r,
        isApproved: isApproved,
        isFeatured: isFeatured,
        isPopular: isPopular,
        isPremium: isPremium,
        isRecent: isRecent,
        isSuspended: isSuspended,
        isUpcoming: isUpcoming,
        expectedRelease: expectedRelease,
        isOnHold: isOnHold,
        holdReason: holdReason,
        holdAt: holdAt,
        hasAds: hasAds,
        price: price,
        submittedBy: submittedBy,
        ownerUid: ownerUid,
        suspensionReason: suspensionReason,
        reportsJson: reportsJson,
        versionHistoryJson: versionHistoryJson,
        addedAt: addedAt,
        downloads: downloads,
        showDownloads: showDownloads,
      );

  /// Visible in the public catalogue (approved, not suspended, not on hold).
  bool get isPublic => isApproved && !isSuspended && !isOnHold;

  bool get isInstallable =>
      isApproved && !isSuspended && !isOnHold && apkUrl.isNotEmpty;

  factory AppModel.fromMap(String id, Map<dynamic, dynamic> map) {
    final screenshotsRaw = map['screenshots']?.toString() ?? '';
    final screenshots = screenshotsRaw
        .split(',')
        .map(normalizeImageUrl)
        .where((s) => s.startsWith('http'))
        .toList();

    double parseRating(dynamic v) {
      if (v == null) return 0.0;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString()) ?? 0.0;
    }

    int parseInt(dynamic v, [int fallback = 0]) {
      if (v == null) return fallback;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? fallback;
    }

    bool parseBool(dynamic v) {
      if (v == null) return false;
      if (v is bool) return v;
      if (v is num) return v != 0;
      final s = v.toString().toLowerCase();
      return s == 'true' || s == '1';
    }

    return AppModel(
      id: id,
      name: map['name']?.toString() ?? 'Unknown',
      packageName: map['packageName']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      developer: map['developer']?.toString() ?? '',
      category: map['category']?.toString() ?? 'Other',
      version: map['version']?.toString() ?? '1.0',
      versionCode: parseInt(map['versionCode'], 1),
      size: map['size']?.toString() ?? '',
      logo: normalizeImageUrl(map['logo']?.toString() ?? ''),
      screenshots: screenshots,
      apkUrl: map['apkUrl']?.toString() ?? '',
      videoUrl: map['videoUrl']?.toString() ?? '',
      changelog: map['changelog']?.toString() ?? '',
      rating: parseRating(map['rating']),
      isApproved: parseBool(map['isApproved']),
      isFeatured: parseBool(map['isFeatured']),
      isPopular: parseBool(map['isPopular']),
      isPremium: parseBool(map['isPremium']),
      isRecent: parseBool(map['isRecent']),
      isSuspended: parseBool(map['isSuspended']),
      isUpcoming: parseBool(map['isUpcoming']),
      expectedRelease: map['expectedRelease']?.toString() ?? '',
      isOnHold: parseBool(map['isOnHold']),
      holdReason: map['holdReason']?.toString() ?? '',
      holdAt: parseInt(map['holdAt'], 0),
      hasAds: parseBool(map['hasAds']),
      price: map['price']?.toString() ?? '',
      submittedBy: map['submittedBy']?.toString() ?? '',
      ownerUid: map['ownerUid']?.toString() ?? '',
      suspensionReason: map['suspensionReason']?.toString() ?? '',
      reportsJson: map['reportsJson']?.toString() ?? '',
      versionHistoryJson: map['versionHistoryJson']?.toString() ?? '',
      addedAt: parseInt(map['addedAt'], 0),
      downloads: parseInt(map['downloads'], 0),
      showDownloads: map['showDownloads'] == null ? true : parseBool(map['showDownloads']),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'packageName': packageName,
        'description': description,
        'developer': developer,
        'category': category,
        'version': version,
        'versionCode': versionCode,
        'size': size,
        'logo': logo,
        'screenshots': screenshots.join(','),
        'apkUrl': apkUrl,
        'videoUrl': videoUrl,
        'changelog': changelog,
        'rating': rating.toString(),
        'isApproved': isApproved,
        'isFeatured': isFeatured,
        'isPopular': isPopular,
        'isPremium': isPremium,
        'isRecent': isRecent,
        'isSuspended': isSuspended,
        'isUpcoming': isUpcoming,
        'expectedRelease': expectedRelease,
        'isOnHold': isOnHold,
        'holdReason': holdReason,
        'holdAt': holdAt,
        'hasAds': hasAds,
        'price': price,
        'submittedBy': submittedBy,
        'suspensionReason': suspensionReason,
        'reportsJson': reportsJson,
        'versionHistoryJson': versionHistoryJson,
        'addedAt': addedAt,
        'downloads': downloads,
        'showDownloads': showDownloads,
      };

  @override
  List<Object?> get props => [id, name, packageName, version, versionCode];
}
