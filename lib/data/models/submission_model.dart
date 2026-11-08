/// A developer's app / update submission waiting for (or past) review:
/// RTDB `submissions/{id}`.
class SubmissionModel {
  final String id;
  final String name;
  final String packageName;
  final String version;
  final int versionCode;
  final String description;
  final String developer;
  final String logo;
  final String apkUrl;
  final String screenshots; // comma separated URLs
  final String category;
  final String size; // what the developer declared, e.g. "18.5 MB"
  final String status; // Pending | Approved | Rejected
  final String feedback;
  final String submittedBy; // user email
  final String changelog;
  final String videoUrl;
  final bool hasAds;
  final bool isUpdateSubmission;
  final bool isUpcoming;
  final String expectedRelease;
  final int createdAt;

  const SubmissionModel({
    required this.id,
    this.name = '',
    this.packageName = '',
    this.version = '',
    this.versionCode = 1,
    this.description = '',
    this.developer = '',
    this.logo = '',
    this.apkUrl = '',
    this.screenshots = '',
    this.category = '',
    this.size = '',
    this.status = 'Pending',
    this.feedback = '',
    this.submittedBy = '',
    this.changelog = '',
    this.videoUrl = '',
    this.hasAds = false,
    this.isUpdateSubmission = false,
    this.isUpcoming = false,
    this.expectedRelease = '',
    this.createdAt = 0,
  });

  /// "18.5" -> "18.5 MB"; already-labelled sizes stay as they are.
  String get sizeLabel {
    final t = size.trim();
    if (t.isEmpty) return '';
    return RegExp(r'[A-Za-z]').hasMatch(t) ? t : '$t MB';
  }

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isApproved => status.toLowerCase() == 'approved';
  bool get isRejected => status.toLowerCase() == 'rejected';

  List<String> get screenshotList => screenshots
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.startsWith('http'))
      .toList();

  factory SubmissionModel.fromMap(String id, Map<dynamic, dynamic> map) {
    bool pb(dynamic v) {
      if (v is bool) return v;
      return v?.toString().toLowerCase() == 'true';
    }

    int pi(dynamic v, int d) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v') ?? d;
    }

    return SubmissionModel(
      id: id,
      name: map['name']?.toString() ?? '',
      packageName: map['packageName']?.toString() ?? '',
      version: map['version']?.toString() ?? '',
      versionCode: pi(map['versionCode'], 1),
      description: map['description']?.toString() ?? '',
      developer: map['developer']?.toString() ?? '',
      logo: map['logo']?.toString() ?? '',
      apkUrl: map['apkUrl']?.toString() ?? '',
      screenshots: map['screenshots']?.toString() ?? '',
      category: map['category']?.toString() ?? '',
      size: map['size']?.toString() ?? '',
      status: map['status']?.toString() ?? 'Pending',
      feedback: map['feedback']?.toString() ?? '',
      submittedBy: map['submittedBy']?.toString() ?? '',
      changelog: map['changelog']?.toString() ?? '',
      videoUrl: map['videoUrl']?.toString() ?? '',
      hasAds: pb(map['hasAds']),
      isUpdateSubmission: pb(map['isUpdateSubmission']),
      isUpcoming: pb(map['isUpcoming']),
      expectedRelease: map['expectedRelease']?.toString() ?? '',
      createdAt: pi(map['createdAt'], 0),
    );
  }
}
