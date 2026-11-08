import '../../core/utils/image_url.dart';

class UserModel {
  final String uid;
  final String displayName;
  final String userName;
  final String email;
  final String profilePhotoUrl;
  final String role;
  final bool isDeveloper;
  final bool isPremiumMember;
  final bool isSuspended;
  final String devBio;
  final String devGithub;
  final String devLocation;
  final String devWebsite;
  final String developerName;
  final bool isEmailVerified;
  final int createdAt;

  const UserModel({
    required this.uid,
    this.displayName = '',
    this.userName = '',
    this.email = '',
    this.profilePhotoUrl = '',
    this.role = 'user',
    this.isDeveloper = false,
    this.isPremiumMember = false,
    this.isSuspended = false,
    this.devBio = '',
    this.devGithub = '',
    this.devLocation = '',
    this.devWebsite = '',
    this.developerName = '',
    this.isEmailVerified = true,
    this.createdAt = 0,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  /// Best name to show for a developer / user.
  String get bestName {
    if (developerName.isNotEmpty) return developerName;
    if (displayName.isNotEmpty) return displayName;
    if (userName.isNotEmpty) return userName;
    return email.contains('@') ? email.split('@').first : 'User';
  }

  factory UserModel.fromMap(String uid, Map<dynamic, dynamic> map) {
    bool pb(dynamic v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      return v?.toString().toLowerCase() == 'true';
    }
    return UserModel(
      uid: uid,
      displayName: map['displayName']?.toString() ?? map['userName']?.toString() ?? '',
      userName: map['userName']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
      profilePhotoUrl: normalizeImageUrl(map['profilePhotoUrl']?.toString() ?? ''),
      role: map['role']?.toString() ?? 'user',
      isDeveloper: pb(map['isDeveloper']),
      isPremiumMember: pb(map['isPremiumMember']),
      isSuspended: pb(map['isSuspended']),
      devBio: map['devBio']?.toString() ?? '',
      devGithub: map['devGithub']?.toString() ?? '',
      devLocation: map['devLocation']?.toString() ?? '',
      devWebsite: map['devWebsite']?.toString() ?? '',
      developerName: (map['devName']?.toString().trim().isNotEmpty == true
          ? map['devName'].toString().trim()
          : (map['developerName']?.toString() ?? '')),
      isEmailVerified: map['isEmailVerified'] == null ? true : pb(map['isEmailVerified']),
      createdAt: (map['createdAt'] is num) ? (map['createdAt'] as num).toInt() : int.tryParse('${map['createdAt']}') ?? 0,
    );
  }
}
