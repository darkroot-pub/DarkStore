/// One message in a 1:1 chat or in the global room.
/// Field names match the Kotlin app's `ChatMessageEntity` / RTDB layout.
class ChatMessageModel {
  final String id;
  final String text;
  final String senderId;
  final String senderName;
  final String senderPhoto;
  final String imageUrl;
  final int timestamp;
  final bool edited;
  final int? editedAt;
  final bool deleted;
  final String replyToId;
  final String replyToText;
  final String replyToName;
  final Map<String, String> reactions; // uid -> emoji

  const ChatMessageModel({
    required this.id,
    this.text = '',
    this.senderId = '',
    this.senderName = '',
    this.senderPhoto = '',
    this.imageUrl = '',
    this.timestamp = 0,
    this.edited = false,
    this.editedAt,
    this.deleted = false,
    this.replyToId = '',
    this.replyToText = '',
    this.replyToName = '',
    this.reactions = const {},
  });

  bool get hasReply => replyToId.isNotEmpty;

  factory ChatMessageModel.fromMap(String id, Map<dynamic, dynamic> map) {
    final rx = <String, String>{};
    final raw = map['reactions'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v != null && '$v'.isNotEmpty && '$v' != 'null') rx['$k'] = '$v';
      });
    }
    bool pb(dynamic v) {
      if (v is bool) return v;
      return v?.toString().toLowerCase() == 'true';
    }

    int? pi(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse('$v');
    }

    final editedAt = pi(map['editedAt']);
    return ChatMessageModel(
      id: map['id']?.toString().isNotEmpty == true ? map['id'].toString() : id,
      text: map['text']?.toString() ?? map['message']?.toString() ?? '',
      senderId: map['senderId']?.toString() ?? map['uid']?.toString() ?? '',
      senderName:
          map['senderName']?.toString() ?? map['name']?.toString() ?? '',
      senderPhoto:
          map['senderPhoto']?.toString() ?? map['photo']?.toString() ?? '',
      imageUrl: map['imageUrl']?.toString() ?? '',
      timestamp: pi(map['timestamp']) ?? 0,
      edited: pb(map['edited']) || (editedAt != null && editedAt > 0),
      editedAt: editedAt,
      deleted: pb(map['deleted']),
      replyToId: map['replyToId']?.toString() ?? '',
      replyToText: map['replyToText']?.toString() ?? '',
      replyToName: map['replyToName']?.toString() ?? '',
      reactions: rx,
    );
  }
}
