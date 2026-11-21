class UpdateConfig {
  final int latestVersionCode;
  final String latestVersionName;
  final String apkDownloadUrl;
  final String updateTitle;
  final String updateMessage;
  final bool forceUpdate;

  /// Phones older than this version code must update (cannot skip), 0 = no minimum.
  final int minVersionCode;

  /// What is new, one point per line (shown as a list in the update dialog).
  final String releaseNotes;

  /// After "Later", ask again only after this many hours (0 = ask at every start).
  final int remindHours;

  const UpdateConfig({
    this.latestVersionCode = 0,
    this.latestVersionName = '',
    this.apkDownloadUrl = '',
    this.updateTitle = '',
    this.updateMessage = '',
    this.forceUpdate = false,
    this.minVersionCode = 0,
    this.releaseNotes = '',
    this.remindHours = 0,
  });

  /// Same update with the "cannot skip" switch decided by the caller.
  UpdateConfig withForce(bool force) => UpdateConfig(
        latestVersionCode: latestVersionCode,
        latestVersionName: latestVersionName,
        apkDownloadUrl: apkDownloadUrl,
        updateTitle: updateTitle,
        updateMessage: updateMessage,
        forceUpdate: force,
        minVersionCode: minVersionCode,
        releaseNotes: releaseNotes,
        remindHours: remindHours,
      );

  /// The notes as a clean list of points.
  List<String> get notes => [
        for (final l in releaseNotes.split('\n'))
          if (l.trim().isNotEmpty) l.trim().replaceFirst(RegExp(r'^[-•*]\s*'), '')
      ];

  static bool _bool(dynamic v) {
    if (v is bool) return v;
    final t = '$v'.toLowerCase();
    return t == 'true' || t == '1';
  }

  factory UpdateConfig.fromMap(Map<dynamic, dynamic> map) {
    int code = 0;
    final raw = map['latestVersionCode'];
    if (raw is int) {
      code = raw;
    } else {
      code = int.tryParse('$raw') ?? 0;
    }
    return UpdateConfig(
      latestVersionCode: code,
      latestVersionName: map['latestVersionName']?.toString() ?? '',
      apkDownloadUrl: map['apkDownloadUrl']?.toString() ?? '',
      updateTitle: map['updateTitle']?.toString() ?? 'Update available',
      updateMessage: map['updateMessage']?.toString() ?? '',
      forceUpdate: _bool(map['forceUpdate']),
      minVersionCode: int.tryParse('${map['minVersionCode'] ?? 0}') ?? 0,
      releaseNotes: map['releaseNotes']?.toString() ?? '',
      remindHours: int.tryParse('${map['remindHours'] ?? 0}') ?? 0,
    );
  }
}
