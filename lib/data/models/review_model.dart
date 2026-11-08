import 'package:equatable/equatable.dart';

class ReviewModel extends Equatable {
  final String id;
  final String appId;
  final String userId;
  final String userName;
  final String msg;
  final int stars;
  final int timestamp;

  const ReviewModel({
    required this.id,
    required this.appId,
    required this.userId,
    required this.userName,
    required this.msg,
    required this.stars,
    required this.timestamp,
  });

  factory ReviewModel.fromMap(String id, Map<dynamic, dynamic> map) {
    return ReviewModel(
      id: id,
      appId: map['appId']?.toString() ?? '',
      userId: map['userId']?.toString() ?? '',
      userName: map['userName']?.toString() ?? 'Anonymous',
      msg: map['msg']?.toString() ?? '',
      stars: (map['stars'] is int)
          ? map['stars'] as int
          : int.tryParse(map['stars']?.toString() ?? '0') ?? 0,
      timestamp: (map['timestamp'] is int)
          ? map['timestamp'] as int
          : int.tryParse(map['timestamp']?.toString() ?? '0') ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'appId': appId,
        'userId': userId,
        'userName': userName,
        'msg': msg,
        'stars': stars.clamp(1, 5),
        'timestamp': timestamp,
      };

  @override
  List<Object?> get props => [id, appId, userId, stars, timestamp];
}
