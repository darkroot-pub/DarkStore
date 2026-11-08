class NoticeModel {
  final String id;
  final String title;
  final String message;
  final String imageUrl;
  final String targetAppId;
  final int timestamp;

  const NoticeModel({
    required this.id,
    this.title = '',
    this.message = '',
    this.imageUrl = '',
    this.targetAppId = '',
    this.timestamp = 0,
  });

  factory NoticeModel.fromMap(String id, Map<dynamic, dynamic> map) {
    return NoticeModel(
      id: id,
      title: map['title']?.toString() ?? '',
      message: map['message']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      targetAppId: map['targetAppId']?.toString() ?? '',
      timestamp: (map['timestamp'] is int)
          ? map['timestamp'] as int
          : int.tryParse('${map['timestamp']}') ?? 0,
    );
  }
}
