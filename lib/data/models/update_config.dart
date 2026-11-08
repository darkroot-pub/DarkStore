class UpdateConfig {
  final int latestVersionCode;
  final String latestVersionName;
  final String apkDownloadUrl;
  final String updateTitle;
  final String updateMessage;
  final bool forceUpdate;

  const UpdateConfig({
    this.latestVersionCode = 0,
    this.latestVersionName = '',
    this.apkDownloadUrl = '',
    this.updateTitle = '',
    this.updateMessage = '',
    this.forceUpdate = false,
  });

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
      forceUpdate: map['forceUpdate'] == true,
    );
  }
}
