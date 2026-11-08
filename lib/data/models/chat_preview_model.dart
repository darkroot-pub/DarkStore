class ChatPreviewModel {
  final String chatId;
  final String otherUid;
  final String otherName;
  final String otherPhoto;
  final String lastMessage;
  final int updatedAt;
  final int unread;

  const ChatPreviewModel({
    required this.chatId,
    required this.otherUid,
    this.otherName = '',
    this.otherPhoto = '',
    this.lastMessage = '',
    this.updatedAt = 0,
    this.unread = 0,
  });

  factory ChatPreviewModel.fromMap(String chatId, Map<dynamic, dynamic> map) {
    return ChatPreviewModel(
      chatId: chatId,
      otherUid: map['otherUid']?.toString() ?? '',
      otherName: map['otherName']?.toString() ?? 'User',
      otherPhoto: map['otherPhoto']?.toString() ?? '',
      lastMessage: map['lastMessage']?.toString() ?? '',
      updatedAt: (map['updatedAt'] is int)
          ? map['updatedAt'] as int
          : int.tryParse('${map['updatedAt']}') ?? 0,
      unread: (map['unread'] is int)
          ? map['unread'] as int
          : int.tryParse('${map['unread']}') ?? 0,
    );
  }
}
