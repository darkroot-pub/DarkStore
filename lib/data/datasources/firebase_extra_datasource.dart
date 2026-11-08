import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/banner_model.dart';
import '../models/notice_model.dart';
import '../models/chat_preview_model.dart';
import '../models/user_model.dart';
import '../models/chat_message_model.dart';
import '../models/collection_model.dart';
import '../models/submission_model.dart';
import '../models/app_config_models.dart';

class FirebaseExtraDatasource {
  final FirebaseDatabase _db;
  FirebaseExtraDatasource({FirebaseDatabase? database})
      : _db = database ?? FirebaseDatabase.instance;

  List<BannerModel> _parseBanners(DataSnapshot snap) {
    if (!snap.exists) {
      debugPrint('banners: snapshot does not exist');
      return [];
    }
    final value = snap.value;
    if (value is! Map) {
      debugPrint('banners: value is ${value.runtimeType}');
      return [];
    }
    final list = <BannerModel>[];
    value.forEach((k, v) {
      if (v is Map) {
        try {
          final b =
              BannerModel.fromMap(k.toString(), Map<dynamic, dynamic>.from(v));
          final url = b.imageUrl;
          final okUrl =
              url.startsWith('http://') || url.startsWith('https://');
          debugPrint(
              'banner ${b.id} active=${b.isActive} url=${url.isNotEmpty} order=${b.order}');
          if (b.isActive && okUrl) list.add(b);
        } catch (e) {
          debugPrint('banner parse error $k: $e');
        }
      }
    });
    list.sort((a, b) => a.order.compareTo(b.order));
    debugPrint('banners active count: ${list.length}');
    return list;
  }

  Future<List<BannerModel>> fetchBanners() async {
    try {
      final snap = await _db.ref('banners').get();
      return _parseBanners(snap);
    } catch (e) {
      debugPrint('fetchBanners error: $e');
      return [];
    }
  }

  Stream<List<BannerModel>> watchBanners() {
    return _db.ref('banners').onValue.map((event) {
      try {
        return _parseBanners(event.snapshot);
      } catch (e) {
        debugPrint('watchBanners error: $e');
        return <BannerModel>[];
      }
    }).handleError((e) {
      debugPrint('watchBanners stream error: $e');
    });
  }

  Future<List<NoticeModel>> fetchNotices() async {
    try {
      final snap = await _db.ref('notices').get();
      if (!snap.exists || snap.value is! Map) return [];
      final list = <NoticeModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) list.add(NoticeModel.fromMap(k.toString(), v));
      });
      list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return list;
    } catch (e) {
      debugPrint('fetchNotices error: $e');
      return [];
    }
  }

  Stream<List<ChatPreviewModel>> watchUserChats(String uid) {
    return _db.ref('userChats/$uid').onValue.map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <ChatPreviewModel>[];
      final list = <ChatPreviewModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) list.add(ChatPreviewModel.fromMap(k.toString(), v));
      });
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  Future<UserModel?> fetchUser(String uid) async {
    final snap = await _db.ref('users/$uid').get();
    if (!snap.exists || snap.value is! Map) return null;
    return UserModel.fromMap(uid, snap.value as Map);
  }

  /// Indexed lookup (`users/.indexOn: email`) – avoids downloading every user.
  Future<UserModel?> fetchUserByEmail(String email) async {
    final tries = <String>{email.trim(), email.trim().toLowerCase()};
    for (final e in tries) {
      if (e.isEmpty) continue;
      final snap = await _db
          .ref('users')
          .orderByChild('email')
          .equalTo(e)
          .limitToFirst(1)
          .get();
      if (!snap.exists || snap.value is! Map) continue;
      final m = Map<dynamic, dynamic>.from(snap.value as Map);
      final k = m.keys.first.toString();
      final v = m.values.first;
      if (v is Map) return UserModel.fromMap(k, v);
    }
    return null;
  }

  Stream<UserModel?> watchUser(String uid) {
    return _db.ref('users/$uid').onValue.map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return null;
      return UserModel.fromMap(uid, snap.value as Map);
    });
  }


  // ---------- Chat (global room + 1:1) ----------
  // Same layout as the Kotlin app:
  //   globalChat/messages/{id}            global room
  //   chats/{chatId}/messages/{id}        1:1 messages (chatId = uidA__uidB, sorted)
  //   chats/{chatId}/meta                 participantA / participantB / last message
  //   userChats/{uid}/{chatId}            inbox row (otherUid, otherName, unread…)
  //   typing/{chatId}/{uid}               "typing" ping (ms)
  //   chatReads/{chatId}/{uid}            last read time (ms) -> "seen" receipt
  static const String globalPath = 'globalChat/messages';

  static String messagesPath(String chatId) => 'chats/$chatId/messages';

  /// Firebase rules require the chat id to start or end with the user's uid:
  /// smallerUid__largerUid (lexicographic order, same as Kotlin `chatIdFor`).
  static String dmChatId(String a, String b) {
    final ids = [a, b]..sort();
    return '${ids[0]}__${ids[1]}';
  }

  static String _newMessageId() {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final rnd = 1000 + (DateTime.now().microsecondsSinceEpoch % 9000);
    return 'm_${ms}_$rnd';
  }

  /// Newest [limit] messages of [path], oldest first.
  Stream<List<ChatMessageModel>> watchMessages(String path, {int limit = 80}) {
    return _db
        .ref(path)
        .orderByKey()
        .limitToLast(limit)
        .onValue
        .map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <ChatMessageModel>[];
      final list = <ChatMessageModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          list.add(ChatMessageModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v)));
        }
      });
      list.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      return list;
    });
  }

  Stream<List<ChatMessageModel>> watchGlobalChat() => watchMessages(globalPath);

  Stream<List<ChatMessageModel>> watchDmMessages(String chatId) =>
      watchMessages(messagesPath(chatId));

  Future<void> sendGlobalMessage({
    required String text,
    required String imageUrl,
    required String senderId,
    required String senderName,
    required String senderPhoto,
    String replyToId = '',
    String replyToText = '',
    String replyToName = '',
  }) async {
    if (text.trim().isEmpty && imageUrl.isEmpty) return;
    final id = _newMessageId();
    await _db.ref('$globalPath/$id').set({
      'id': id,
      'senderId': senderId,
      'text': text,
      'imageUrl': imageUrl,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      if (senderName.isNotEmpty) 'senderName': senderName,
      if (senderPhoto.isNotEmpty) 'senderPhoto': senderPhoto,
      if (replyToId.isNotEmpty) ...{
        'replyToId': replyToId,
        'replyToText': replyToText,
        'replyToName': replyToName,
      },
    });
  }

  /// Sends a 1:1 message and updates both inbox rows.
  Future<void> sendDmMessage({
    required String myUid,
    required String myName,
    required String myPhoto,
    required String otherUid,
    required String otherName,
    required String otherPhoto,
    required String text,
    String imageUrl = '',
    String replyToId = '',
    String replyToText = '',
    String replyToName = '',
  }) async {
    if (myUid.isEmpty || otherUid.isEmpty) return;
    if (text.trim().isEmpty && imageUrl.isEmpty) return;
    final chatId = dmChatId(myUid, otherUid);
    final id = _newMessageId();
    final now = DateTime.now().millisecondsSinceEpoch;
    final preview = text.trim().isNotEmpty
        ? (text.length > 120 ? text.substring(0, 120) : text)
        : '📷 Photo';

    await _db.ref('${messagesPath(chatId)}/$id').set({
      'id': id,
      'senderId': myUid,
      'text': text,
      'imageUrl': imageUrl,
      'timestamp': now,
      if (replyToId.isNotEmpty) ...{
        'replyToId': replyToId,
        'replyToText': replyToText,
        'replyToName': replyToName,
      },
    });

    final ids = [myUid, otherUid]..sort();
    try {
      await _db.ref('chats/$chatId/meta').update({
        'updatedAt': now,
        'lastMessage': preview,
        'lastSenderId': myUid,
        'participantA': ids.first,
        'participantB': ids.last,
      });
    } catch (e) {
      debugPrint('chat meta update failed: $e');
    }

    await _db.ref('userChats/$myUid/$chatId').update({
      'otherUid': otherUid,
      'otherName': otherName,
      'otherPhoto': otherPhoto,
      'lastMessage': preview,
      'updatedAt': now,
      'unread': 0,
    });

    // The other person's inbox row is not readable by us, so the unread
    // counter is bumped with a server-side increment (never read-then-write).
    try {
      await _db.ref('userChats/$otherUid/$chatId').update({
        'otherUid': myUid,
        'otherName': myName,
        'otherPhoto': myPhoto,
        'lastMessage': preview,
        'updatedAt': now,
        'unread': ServerValue.increment(1),
      });
    } catch (e) {
      debugPrint('unread bump failed: $e');
    }
  }

  Future<void> editMessage(String path, String id, String newText) {
    return _db.ref('$path/$id').update({
      'text': newText,
      'edited': true,
      'editedAt': DateTime.now().millisecondsSinceEpoch,
    });
  }

  /// Soft delete: the row stays (replies keep making sense) but its content
  /// is wiped for everyone.
  Future<void> deleteMessage(String path, String id) {
    return _db.ref('$path/$id').update({
      'deleted': true,
      'text': '',
      'imageUrl': '',
      'replyToId': '',
      'replyToText': '',
      'replyToName': '',
      'reactions': null,
    });
  }

  /// [emoji] == null removes my reaction.
  Future<void> reactToMessage(
      String path, String id, String uid, String? emoji) async {
    final ref = _db.ref('$path/$id/reactions/$uid');
    if (emoji == null || emoji.isEmpty) {
      await ref.remove();
    } else {
      await ref.set(emoji);
    }
  }

  /// "I'm typing" ping — readers treat anything older than ~6 s as stopped.
  Future<void> pingTyping(String chatId, String uid) async {
    try {
      await _db
          .ref('typing/$chatId/$uid')
          .set(DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Stream<int> watchPeerTypingAt(String chatId, String peerUid) {
    return _db.ref('typing/$chatId/$peerUid').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is int) return v;
      return int.tryParse('$v') ?? 0;
    });
  }

  Stream<int> watchPeerReadAt(String chatId, String peerUid) {
    return _db.ref('chatReads/$chatId/$peerUid').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is int) return v;
      return int.tryParse('$v') ?? 0;
    });
  }

  /// Clears my unread counter and leaves a "seen" receipt for the peer.
  Future<void> markChatRead(String uid, String chatId) async {
    try {
      await _db.ref('userChats/$uid/$chatId/unread').set(0);
    } catch (_) {}
    try {
      await _db
          .ref('chatReads/$chatId/$uid')
          .set(DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  // ---------- Developers directory ----------
  Future<List<UserModel>> fetchDevelopers() async {
    try {
      final snap = await _db.ref('users').get();
      if (!snap.exists || snap.value is! Map) return [];
      final list = <UserModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final u = UserModel.fromMap(k.toString(), Map<dynamic, dynamic>.from(v));
          if (u.isDeveloper && !u.isSuspended) list.add(u);
        }
      });
      list.sort((a, b) => a.displayName
          .toLowerCase()
          .compareTo(b.displayName.toLowerCase()));
      return list;
    } catch (e) {
      return [];
    }
  }

  /// Every non-suspended user (developers, admins, members).
  /// Only the users whose [child] equals [value] (needs `.indexOn`).
  Stream<List<UserModel>> watchUsersWhere(String child, Object value) {
    return _db
        .ref('users')
        .orderByChild(child)
        .equalTo(value)
        .onValue
        .map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <UserModel>[];
      final list = <UserModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final u = UserModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
          if (!u.isSuspended) list.add(u);
        }
      });
      return list;
    });
  }

  Stream<List<UserModel>> watchAllUsers() {
    return _db.ref('users').onValue.map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <UserModel>[];
      final list = <UserModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final u = UserModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
          if (!u.isSuspended) list.add(u);
        }
      });
      return list;
    });
  }

  Stream<List<UserModel>> watchDevelopers() {
    // Only developer accounts (indexed query), not the whole users node.
    return _db
        .ref('users')
        .orderByChild('isDeveloper')
        .equalTo(true)
        .onValue
        .map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <UserModel>[];
      final list = <UserModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final u = UserModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
          if (u.isDeveloper && !u.isSuspended) list.add(u);
        }
      });
      list.sort((a, b) => a.displayName
          .toLowerCase()
          .compareTo(b.displayName.toLowerCase()));
      return list;
    });
  }


  // ---------- Collections ----------
  Stream<List<CollectionModel>> watchCollections() {
    return _db.ref('collections').onValue.map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <CollectionModel>[];
      final list = <CollectionModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final c = CollectionModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
          if (c.isActive) list.add(c);
        }
      });
      list.sort((a, b) => a.order.compareTo(b.order));
      return list;
    });
  }

  // ---------- Follow ----------
  Stream<bool> watchIsFollowing(String myUid, String developerUid) {
    return _db.ref('following/$myUid/$developerUid').onValue.map((e) {
      final v = e.snapshot.value;
      return v == true || v?.toString() == 'true';
    });
  }

  Stream<int> watchFollowerCount(String developerUid) {
    return _db.ref('followers/$developerUid').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is Map) return v.length;
      return 0;
    });
  }

  /// One atomic multi-path write, same as the Kotlin `setFollowing`.
  Future<void> setFollowing(
      String myUid, String developerUid, bool follow) async {
    await _db.ref().update({
      'followers/$developerUid/$myUid': follow ? true : null,
      'following/$myUid/$developerUid': follow ? true : null,
    });
  }

  Future<void> follow(String myUid, String developerUid) =>
      setFollowing(myUid, developerUid, true);

  Future<void> unfollow(String myUid, String developerUid) =>
      setFollowing(myUid, developerUid, false);

  /// uids that follow [uid].
  Stream<List<String>> watchFollowerIds(String uid) {
    return _db.ref('followers/$uid').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is Map) return v.keys.map((k) => '$k').toList();
      return <String>[];
    });
  }

  /// uids that [uid] follows.
  Stream<List<String>> watchFollowingIds(String uid) {
    return _db.ref('following/$uid').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is Map) return v.keys.map((k) => '$k').toList();
      return <String>[];
    });
  }

  // ---------- Policy ----------
  Future<Map<String, dynamic>> fetchAppPolicy() async {
    final snap = await _db.ref('app_policy').get();
    if (!snap.exists || snap.value is! Map) return {};
    return Map<String, dynamic>.from(
        (snap.value as Map).map((k, v) => MapEntry(k.toString(), v)));
  }

  // ---------- Reports ----------
  /// Feedback about DarkStore itself (`darkstoreReports/{id}`), same fields
  /// as the Kotlin `DarkstoreReport`.
  Future<void> submitDarkstoreReport({
    required String category,
    required String message,
    required String reporterUid,
    required String reporterEmail,
    required String reporterName,
    required String appVersion,
    required String device,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = 'rep_${now}_${1000 + (now % 9000)}';
    await _db.ref('darkstoreReports/$id').set({
      'id': id,
      'category': category,
      'message': message.length > 1000 ? message.substring(0, 1000) : message,
      'reporterUid': reporterUid,
      'reporterEmail': reporterEmail,
      'reporterName': reporterName,
      'appVersion': appVersion,
      'device': device,
      'createdAt': now,
    });
  }

  /// Reports a single app: appended to `apps/{id}/reportsJson` as
  /// "email: reason" separated by `||` (the Kotlin format). If the rules do
  /// not allow that write, falls back to a `darkstoreReports` record.
  Future<void> reportApp({
    required String appId,
    required String appName,
    required String reporterUid,
    required String reporterEmail,
    required String reason,
  }) async {
    final line = '$reporterEmail: $reason';
    try {
      final ref = _db.ref('apps/$appId/reportsJson');
      final snap = await ref.get();
      final cur = snap.value?.toString() ?? '';
      await ref.set(cur.isEmpty ? line : '$cur||$line');
    } catch (e) {
      debugPrint('reportApp direct write failed ($e) – using darkstoreReports');
      // NOTE: rules cap `category` at 30 chars and `message` at 1000.
      final msg = '[$appName | $appId] $reason';
      await submitDarkstoreReport(
        category: 'App report',
        message: msg.length > 1000 ? msg.substring(0, 1000) : msg,
        reporterUid: reporterUid,
        reporterEmail: reporterEmail,
        reporterName: '',
        appVersion: '',
        device: '',
      );
    }
  }

  // ---------- Hold / resume (developer) ----------
  /// Un-publishes (or re-publishes) one of the developer's own apps. All app
  /// data stays in the database; only `isOnHold` flips, which the public
  /// catalogue filters on. `isApproved` is never touched, so the
  /// `apps/{id}` write rule for owners keeps allowing it.
  Future<void> setAppHold({
    required String appId,
    required bool hold,
    String reason = '',
  }) async {
    final r = reason.trim();
    await _db.ref('apps/$appId').update({
      'isOnHold': hold,
      'holdReason': hold ? (r.length > 300 ? r.substring(0, 300) : r) : '',
      'holdAt': hold ? DateTime.now().millisecondsSinceEpoch : 0,
    });
  }

  // ---------- Submissions (developer) ----------
  Stream<List<SubmissionModel>> watchMySubmissions(String email) {
    // Only MY submissions are downloaded (indexed query), not everyone's.
    return _db
        .ref('submissions')
        .orderByChild('submittedBy')
        .equalTo(email)
        .onValue
        .map((event) {
      final snap = event.snapshot;
      if (!snap.exists || snap.value is! Map) return <SubmissionModel>[];
      final list = <SubmissionModel>[];
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          final s = SubmissionModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
          if (s.submittedBy.toLowerCase() == email.toLowerCase()) {
            list.add(s);
          }
        }
      });
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Only what the anti-spam checks need: my submissions + the ones for the
  /// same package (two indexed queries instead of the whole node).
  Future<List<SubmissionModel>> fetchSubmissionsFor(
      String email, String packageName) async {
    final out = <String, SubmissionModel>{};
    Future<void> add(String child, String value) async {
      final snap = await _db
          .ref('submissions')
          .orderByChild(child)
          .equalTo(value)
          .get();
      if (!snap.exists || snap.value is! Map) return;
      (snap.value as Map).forEach((k, v) {
        if (v is Map) {
          out[k.toString()] = SubmissionModel.fromMap(
              k.toString(), Map<dynamic, dynamic>.from(v));
        }
      });
    }

    await add('submittedBy', email);
    await add('packageName', packageName);
    return out.values.toList();
  }

  /// Every submission once (admin tools only — big download).
  Future<List<SubmissionModel>> fetchAllSubmissions() async {
    final snap = await _db.ref('submissions').get();
    if (!snap.exists || snap.value is! Map) return [];
    final list = <SubmissionModel>[];
    (snap.value as Map).forEach((k, v) {
      if (v is Map) {
        list.add(SubmissionModel.fromMap(
            k.toString(), Map<dynamic, dynamic>.from(v)));
      }
    });
    return list;
  }

  /// `submissionLocks/{key}` key for a package (same rule as Kotlin).
  static String packageLockKey(String packageName) {
    final k = packageName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return k.length > 150 ? k.substring(0, 150) : k;
  }

  /// Owner email of the current lock, '' when free, null when the check failed.
  Future<String?> fetchSubmissionLockOwner(String packageName) async {
    try {
      final snap =
          await _db.ref('submissionLocks/${packageLockKey(packageName)}').get();
      if (!snap.exists || snap.value == null) return '';
      return snap.value.toString();
    } catch (_) {
      return null;
    }
  }

  Future<bool> acquireSubmissionLock(String packageName, String email) async {
    try {
      await _db
          .ref('submissionLocks/${packageLockKey(packageName)}')
          .set(email);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> releaseSubmissionLock(String packageName) async {
    try {
      await _db.ref('submissionLocks/${packageLockKey(packageName)}').remove();
    } catch (_) {}
  }

  /// Writes `submissions/{id}`.
  Future<void> saveSubmission(String id, Map<String, Object?> data) async {
    await _db.ref('submissions/$id').set(data);
  }

  Future<void> deleteSubmission(String id) async {
    await _db.ref('submissions/$id').remove();
  }

  // ---------- Config nodes ----------
  Future<MaintenanceConfig> fetchMaintenance() async {
    try {
      final snap = await _db.ref('maintenanceConfig').get();
      if (!snap.exists || snap.value is! Map) return const MaintenanceConfig();
      return MaintenanceConfig.fromMap(snap.value as Map);
    } catch (_) {
      return const MaintenanceConfig();
    }
  }

  Stream<MaintenanceConfig> watchMaintenance() {
    return _db.ref('maintenanceConfig').onValue.map((e) {
      final v = e.snapshot.value;
      if (v is Map) return MaintenanceConfig.fromMap(v);
      return const MaintenanceConfig();
    });
  }

  Future<UnityAdsConfig> fetchUnityAdsConfig() async {
    try {
      final snap = await _db.ref('unityAdsConfig').get();
      if (!snap.exists || snap.value is! Map) return const UnityAdsConfig();
      return UnityAdsConfig.fromMap(snap.value as Map);
    } catch (_) {
      return const UnityAdsConfig();
    }
  }

  /// Records that this account accepted the terms (`terms_agreements/{id}`).
  Future<void> saveTermsAgreement({
    required String id,
    required String email,
    required String name,
    String version = 'v1',
  }) async {
    await _db.ref('terms_agreements/$id').set({
      'id': id,
      'userEmail': email,
      'userName': name,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'version': version,
    });
  }

  // ---------- Profile update ----------
  Future<void> updateUserProfile(String uid, Map<String, dynamic> data) async {
    await _db.ref('users/$uid').update(data);
  }

}
