import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_config_models.dart';
import '../models/banner_model.dart';
import '../models/chat_message_model.dart';
import '../models/chat_preview_model.dart';
import '../models/collection_model.dart';
import '../models/notice_model.dart';
import '../models/submission_model.dart';
import '../models/user_model.dart';
import '../supabase/sb.dart';

/// Everything except apps and reviews, on Supabase. Method names and
/// signatures are the same as the old Firebase datasource, so screens did not
/// have to change.
class SupabaseExtraDatasource {
  SupabaseExtraDatasource();

  // ===================================================== banners / notices
  static List<BannerModel> _banners(Object raw) {
    final list = <BannerModel>[];
    for (final r in (raw as List)) {
      final m = Map<String, dynamic>.from(r as Map);
      final b = BannerModel.fromMap(Sb.s(m['id']), {
        'title': Sb.s(m['title']),
        'subtitle': Sb.s(m['subtitle']),
        'imageUrl': Sb.s(m['image_url']),
        'buttonText': Sb.s(m['button_text']),
        'targetType': Sb.s(m['target_type']),
        'targetValue': Sb.s(m['target_value']),
        'isActive': m['is_active'] == true,
        'order': m['sort_order'] ?? 0,
        'createdAt': Sb.ms(m['created_at']),
        'endsAt': Sb.ms(m['ends_at']),
      });
      final expired = b.endsAt > 0 && b.endsAt <= DateTime.now().millisecondsSinceEpoch;
      final ok = b.imageUrl.startsWith('http://') || b.imageUrl.startsWith('https://');
      if (b.isActive && ok && !expired) list.add(b);
    }
    list.sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  Future<Object> _bannersRaw() async =>
      await Sb.c.from('banners').select().order('sort_order');

  Future<List<BannerModel>> fetchBanners() async {
    try {
      return _banners(await _bannersRaw());
    } catch (e) {
      debugPrint('fetchBanners error: $e');
      return [];
    }
  }

  Stream<List<BannerModel>> watchBanners() => Sb.live<List<BannerModel>>(
        tables: const ['banners'],
        fetch: _bannersRaw,
        parse: _banners,
        cacheKey: 'banners',
      );

  List<NoticeModel> _notices(Object raw) {
    final list = <NoticeModel>[];
    for (final r in (raw as List)) {
      final m = Map<String, dynamic>.from(r as Map);
      list.add(NoticeModel.fromMap(Sb.s(m['id']), {
        'title': Sb.s(m['title']),
        'message': Sb.s(m['message']),
        'imageUrl': Sb.s(m['image_url']),
        'targetAppId': Sb.s(m['target_app_id']),
        'timestamp': Sb.ms(m['created_at']),
      }));
    }
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  }

  Future<List<NoticeModel>> fetchNotices() async {
    try {
      return _notices(await Sb.c.from('notices').select());
    } catch (e) {
      debugPrint('fetchNotices error: $e');
      return [];
    }
  }

  // ===================================================== users
  static UserModel _user(Map<String, dynamic> r) =>
      UserModel.fromMap(Sb.s(r['uid']), Sb.user(r));

  Future<UserModel?> fetchUser(String uid) async {
    if (uid.isEmpty) return null;
    final table = uid == Sb.uid ? 'users' : 'public_profiles';
    final r = await Sb.c.from(table).select().eq('uid', uid).limit(1);
    final l = Sb.rows(r);
    return l.isEmpty ? null : _user(l.first);
  }

  /// E-mail addresses are private now: only the signed-in user's own e-mail can
  /// be resolved. (Apps carry `ownerUid`, so nothing needs this any more.)
  Future<UserModel?> fetchUserByEmail(String email) async {
    final me = Sb.uid;
    if (me.isEmpty) return null;
    final u = await fetchUser(me);
    if (u != null && u.email.toLowerCase() == email.trim().toLowerCase()) return u;
    return null;
  }

  /// Own profile: Realtime. Anyone else: refreshed every 90 s (profiles of
  /// other people are not row-level readable, only through `public_profiles`).
  Stream<UserModel?> watchUser(String uid) {
    if (uid.isEmpty) return Stream.value(null);
    return Sb.live<UserModel?>(
      tables: uid == Sb.uid ? const ['users'] : const [],
      localTables: const ['users'],
      // safety net next to Realtime: own profile 30 s, other people 90 s
      poll: uid == Sb.uid
          ? const Duration(seconds: 30)
          : const Duration(seconds: 90),
      cacheKey: uid == Sb.uid ? 'me_$uid' : null,
      fetch: () async {
        final table = uid == Sb.uid ? 'users' : 'public_profiles';
        return await Sb.c.from(table).select().eq('uid', uid).limit(1);
      },
      parse: (raw) {
        final l = Sb.rows(raw);
        return l.isEmpty ? null : _user(l.first);
      },
    );
  }

  List<UserModel> _userList(Object raw) =>
      Sb.rows(raw).map(_user).toList();

  Future<List<UserModel>> fetchDevelopers() async {
    final r = await Sb.c
        .from('public_profiles')
        .select()
        .eq('is_developer', true)
        .eq('is_suspended', false);
    return _userList(r);
  }

  Stream<List<UserModel>> watchDevelopers() => Sb.live<List<UserModel>>(
        tables: const [],
        localTables: const ['users'],
        poll: const Duration(seconds: 120),
        cacheKey: 'developers',
        fetch: () async => await Sb.c
            .from('public_profiles')
            .select()
            .eq('is_developer', true)
            .eq('is_suspended', false),
        parse: (raw) {
          final l = _userList(raw);
          l.sort((a, b) => a.displayName
              .toLowerCase()
              .compareTo(b.displayName.toLowerCase()));
          return l;
        },
      );

  /// Admins (`role` = admin) or premium members (`isPremiumMember` = true).
  Stream<List<UserModel>> watchUsersWhere(String child, Object value) {
    final col = child == 'role' ? 'is_admin' : 'is_premium_member';
    final want = child == 'role' ? value == 'admin' : value == true;
    return Sb.live<List<UserModel>>(
      tables: const [],
      localTables: const ['users'],
      poll: const Duration(minutes: 5),
      cacheKey: 'users_$col',
      fetch: () async =>
          await Sb.c.from('public_profiles').select().eq(col, want),
      parse: _userList,
    );
  }

  Stream<List<UserModel>> watchAllUsers() => Sb.live<List<UserModel>>(
        tables: const [],
        poll: const Duration(minutes: 5),
        fetch: () async => await Sb.c.from('public_profiles').select().limit(1000),
        parse: _userList,
      );

  /// Returns true when a profile row was actually updated (false = the row does
  /// not exist yet or is not visible: the caller must create it first).
  Future<bool> updateUserProfile(String uid, Map<String, dynamic> data) async {
    const cols = {
      'displayName': 'display_name',
      'userName': 'user_name',
      'devName': 'dev_name',
      'devBio': 'dev_bio',
      'devLocation': 'dev_location',
      'devGithub': 'dev_github',
      'devWebsite': 'dev_website',
      'profilePhotoUrl': 'profile_photo_url',
      'isDeveloper': 'is_developer',
      'isEmailVerified': 'is_email_verified',
    };
    final row = <String, Object?>{};
    data.forEach((k, v) {
      final c = cols[k];
      if (c != null) row[c] = v;
    });
    if (row.isEmpty) return true;
    final res = await Sb.c.from('users').update(row).eq('uid', uid).select('uid');
    final ok = (res as List).isNotEmpty;
    if (ok) Sb.notify('users');
    return ok;
  }

  // ===================================================== chat
  static const String globalPath = 'globalChat/messages';
  static String messagesPath(String chatId) => 'chats/$chatId/messages';

  /// smallerUid__largerUid (same id as before, so old chats keep their id).
  static String dmChatId(String a, String b) {
    final ids = [a, b]..sort();
    return '${ids[0]}__${ids[1]}';
  }

  static String _newMessageId() {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final rnd = 1000 + (DateTime.now().microsecondsSinceEpoch % 9000);
    return 'm_${ms}_$rnd';
  }

  static String _chatOf(String path) {
    final p = path.split('/');
    return p.length >= 2 ? p[1] : '';
  }

  Stream<List<ChatPreviewModel>> watchUserChats(String uid) =>
      Sb.live<List<ChatPreviewModel>>(
        tables: const ['chats', 'chat_messages', 'chat_reads'],
        cacheKey: 'inbox_$uid',
        fetch: () async =>
            await Sb.c.from('my_inbox').select().order('updated_at', ascending: false),
        parse: (raw) {
          final list = <ChatPreviewModel>[];
          for (final m in Sb.rows(raw)) {
            list.add(ChatPreviewModel.fromMap(Sb.s(m['chat_id']), {
              'otherUid': Sb.s(m['other_uid']),
              'otherName': Sb.s(m['other_name']),
              'otherPhoto': Sb.s(m['other_photo']),
              'lastMessage': Sb.s(m['last_message']),
              'updatedAt': Sb.ms(m['updated_at']),
              'unread': m['unread'] ?? 0,
            }));
          }
          list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          return list;
        },
      );

  /// Newest [limit] messages of [path], oldest first (live).
  Stream<List<ChatMessageModel>> watchMessages(String path, {int limit = 80}) {
    final global = path == globalPath;
    final Stream<List<Map<String, dynamic>>> src = global
        ? Sb.c
            .from('global_messages')
            .stream(primaryKey: ['id'])
            .order('created_at', ascending: false)
            .limit(limit)
        : Sb.c
            .from('chat_messages')
            .stream(primaryKey: ['id'])
            .eq('chat_id', _chatOf(path))
            .order('created_at', ascending: false)
            .limit(limit);
    return src.map((rows) {
      final list = rows
          .map((r) => ChatMessageModel.fromMap(
              Sb.s(r['id']), Sb.message(r, global: global)))
          .toList();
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
    await Sb.c.from('global_messages').insert({
      'id': _newMessageId(),
      'sender_id': senderId,
      'sender_name': senderName,
      'sender_photo': senderPhoto,
      'text': text,
      'image_url': imageUrl,
      'reply_to_id': replyToId,
      'reply_to_text': replyToText,
      'reply_to_name': replyToName,
    });
  }

  /// Sends a 1:1 message. The inbox (names, unread counters) is computed by the
  /// database — nothing else to update.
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
    final ids = [myUid, otherUid]..sort();
    final preview = text.trim().isNotEmpty
        ? (text.length > 120 ? text.substring(0, 120) : text)
        : '📷 Photo';
    await Sb.c.from('chats').upsert({
      'chat_id': chatId,
      'participant_a': ids.first,
      'participant_b': ids.last,
      'last_message': preview,
      'last_sender_id': myUid,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'chat_id');
    Sb.notify('chats');
    await Sb.c.from('chat_messages').insert({
      'id': _newMessageId(),
      'chat_id': chatId,
      'sender_id': myUid,
      'text': text,
      'image_url': imageUrl,
      'reply_to_id': replyToId,
      'reply_to_text': replyToText,
      'reply_to_name': replyToName,
    });
  }

  String _tableOf(String path) =>
      path == globalPath ? 'global_messages' : 'chat_messages';

  Future<void> editMessage(String path, String id, String newText) async {
    await Sb.c.from(_tableOf(path)).update({
      'text': newText,
      'edited': true,
      'edited_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  /// Soft delete: the row stays (replies keep making sense), content wiped.
  Future<void> deleteMessage(String path, String id) async {
    await Sb.c.rpc('delete_message', params: {
      'p_table': path == globalPath ? 'global' : 'dm',
      'p_msg': id,
    });
  }

  /// [emoji] == null removes my reaction.
  Future<void> reactToMessage(
      String path, String id, String uid, String? emoji) async {
    await Sb.c.rpc('set_reaction', params: {
      'p_table': path == globalPath ? 'global' : 'dm',
      'p_msg': id,
      'p_emoji': emoji ?? '',
    });
  }

  // ---- typing: Realtime broadcast (nothing is stored) ----------------------
  static final Map<String, _TypingHub> _hubs = {};
  _TypingHub _hub(String chatId) =>
      _hubs.putIfAbsent(chatId, () => _TypingHub(chatId));

  Future<void> pingTyping(String chatId, String uid) async {
    try {
      await _hub(chatId).send(uid);
    } catch (_) {}
  }

  Stream<int> watchPeerTypingAt(String chatId, String peerUid) =>
      _hub(chatId).stream.where((e) => e.$1 == peerUid).map((e) => e.$2);

  Stream<int> watchPeerReadAt(String chatId, String peerUid) => Sb.c
      .from('chat_reads')
      .stream(primaryKey: ['chat_id', 'uid'])
      .eq('chat_id', chatId)
      .map((rows) {
        for (final r in rows) {
          if (Sb.s(r['uid']) == peerUid) return Sb.ms(r['last_read_at']);
        }
        return 0;
      });

  /// Leaves a "seen" receipt (unread counters are computed from it).
  Future<void> markChatRead(String uid, String chatId) async {
    try {
      await Sb.c.from('chat_reads').upsert({
        'chat_id': chatId,
        'uid': uid,
        'last_read_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'chat_id,uid');
      Sb.notify('chat_reads');
    } catch (_) {}
  }

  // ===================================================== collections
  Stream<List<CollectionModel>> watchCollections() =>
      Sb.live<List<CollectionModel>>(
        tables: const ['collections', 'collection_apps'],
        cacheKey: 'collections',
        fetch: () async {
          final cols = await Sb.c.from('collections').select().order('sort_order');
          final links = await Sb.c
              .from('collection_apps')
              .select()
              .order('position');
          return {'c': cols, 'l': links};
        },
        parse: (raw) {
          final m = raw as Map;
          final byCol = <String, List<String>>{};
          for (final l in Sb.rows(m['l'])) {
            byCol.putIfAbsent(Sb.s(l['collection_id']), () => []).add(Sb.s(l['app_id']));
          }
          final list = <CollectionModel>[];
          for (final r in Sb.rows(m['c'])) {
            final id = Sb.s(r['id']);
            final c = CollectionModel.fromMap(id, {
              'title': Sb.s(r['title']),
              'titleHi': Sb.s(r['title_hi']),
              'titleNe': Sb.s(r['title_ne']),
              'subtitle': Sb.s(r['subtitle']),
              'subtitleHi': Sb.s(r['subtitle_hi']),
              'subtitleNe': Sb.s(r['subtitle_ne']),
              'color': Sb.s(r['color']),
              'imageUrl': Sb.s(r['image_url']),
              'appIds': byCol[id] ?? <String>[],
              'order': r['sort_order'] ?? 0,
              'createdAt': Sb.ms(r['created_at']),
              'isActive': r['is_active'] == true,
            });
            if (c.isActive) list.add(c);
          }
          list.sort((a, b) => a.order.compareTo(b.order));
          return list;
        },
      );

  // ===================================================== follow
  Stream<bool> watchIsFollowing(String myUid, String developerUid) => Sb.c
      .from('follows')
      .stream(primaryKey: ['follower_uid', 'following_uid'])
      .eq('follower_uid', myUid)
      .map((rows) => rows.any((r) => Sb.s(r['following_uid']) == developerUid));

  Stream<int> watchFollowerCount(String developerUid) => Sb.c
      .from('follows')
      .stream(primaryKey: ['follower_uid', 'following_uid'])
      .eq('following_uid', developerUid)
      .map((rows) => rows.length);

  Future<void> setFollowing(
      String myUid, String developerUid, bool follow) async {
    if (follow) {
      await Sb.c.from('follows').upsert({
        'follower_uid': myUid,
        'following_uid': developerUid,
      }, onConflict: 'follower_uid,following_uid');
    } else {
      await Sb.c
          .from('follows')
          .delete()
          .eq('follower_uid', myUid)
          .eq('following_uid', developerUid);
    }
  }

  Future<void> follow(String myUid, String developerUid) =>
      setFollowing(myUid, developerUid, true);

  Future<void> unfollow(String myUid, String developerUid) =>
      setFollowing(myUid, developerUid, false);

  Stream<List<String>> watchFollowerIds(String uid) => Sb.c
      .from('follows')
      .stream(primaryKey: ['follower_uid', 'following_uid'])
      .eq('following_uid', uid)
      .map((rows) => rows.map((r) => Sb.s(r['follower_uid'])).toList());

  Stream<List<String>> watchFollowingIds(String uid) => Sb.c
      .from('follows')
      .stream(primaryKey: ['follower_uid', 'following_uid'])
      .eq('follower_uid', uid)
      .map((rows) => rows.map((r) => Sb.s(r['following_uid'])).toList());

  // ===================================================== policy / reports
  Future<Map<String, dynamic>> fetchAppPolicy() async {
    final r = Sb.rows(await Sb.c
        .from('app_policy')
        .select()
        .order('updated_at', ascending: false)
        .limit(1));
    if (r.isEmpty) return {};
    final m = r.first;
    return {
      'version': Sb.s(m['version']),
      'title': Sb.s(m['title']),
      'content': Sb.s(m['content']),
      'updatedAt': Sb.s(m['updated_at']),
      'updatedBy': Sb.s(m['updated_by']),
    };
  }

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
    await Sb.c.from('darkstore_reports').insert({
      'id': 'rep_${now}_${1000 + (now % 9000)}',
      'category': category,
      'message': message.length > 1000 ? message.substring(0, 1000) : message,
      'reporter_uid': reporterUid,
      'reporter_email': reporterEmail,
      'reporter_name': reporterName,
      'app_version': appVersion,
      'device': device,
    });
  }

  Future<void> reportApp({
    required String appId,
    required String appName,
    required String reporterUid,
    required String reporterEmail,
    required String reason,
  }) async {
    await Sb.c.rpc('report_app', params: {
      'p_app': appId,
      'p_email': reporterEmail,
      'p_reason': reason,
    });
  }

  Future<void> setAppHold({
    required String appId,
    required bool hold,
    String reason = '',
  }) async {
    await Sb.c.rpc('set_app_hold', params: {
      'p_app': appId,
      'p_hold': hold,
      'p_reason': reason.trim(),
    });
  }

  /// Owner-only edit of a published app's store page (name, description, icon, screenshots, video, ads,
  /// size). Goes through the `update_my_app` function (docs/supabase_edit_app.sql); version, approval and
  /// the APK link cannot be changed this way.
  Future<void> updateMyApp({
    required String appId,
    required String name,
    required String description,
    required String category,
    required String logo,
    required List<String> screenshots,
    String videoUrl = '',
    bool hasAds = false,
    String size = '',
    String expectedRelease = '',
  }) async {
    await Sb.c.rpc('update_my_app', params: {
      'p_app_id': appId,
      'p_name': name,
      'p_description': description,
      'p_category': category,
      'p_logo': logo,
      'p_screenshots': screenshots,
      'p_video_url': videoUrl,
      'p_has_ads': hasAds,
      'p_size': size.isEmpty ? null : size,
      'p_expected_release': expectedRelease.isEmpty ? null : expectedRelease,
    });
  }

  // ===================================================== submissions
  List<SubmissionModel> _subs(Object raw) {
    final list = <SubmissionModel>[];
    for (final r in Sb.rows(raw)) {
      list.add(SubmissionModel.fromMap(Sb.s(r['id']), Sb.submission(r)));
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// MY submissions only (row-level security hides everyone else's).
  Stream<List<SubmissionModel>> watchMySubmissions(String email) => Sb.c
      .from('submissions')
      .stream(primaryKey: ['id'])
      .eq('submitted_by_uid', Sb.uid)
      .map(_subs);

  /// My submissions (the database itself blocks a second Pending submission
  /// for one package and enforces the 3-pending / 5-per-day limits).
  Future<List<SubmissionModel>> fetchSubmissionsFor(
      String email, String packageName) async {
    final r = await Sb.c
        .from('submissions')
        .select()
        .eq('submitted_by_uid', Sb.uid);
    return _subs(r);
  }

  Future<List<SubmissionModel>> fetchAllSubmissions() =>
      fetchSubmissionsFor('', '');

  static String packageLockKey(String packageName) => packageName
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');

  // The Firebase "lock" is now a unique index in the database; these keep the
  // screen's flow unchanged.
  /// '' = nobody holds the package (the caller treats null as "could not check").
  Future<String?> fetchSubmissionLockOwner(String packageName) async => '';
  Future<bool> acquireSubmissionLock(String packageName, String email) async => true;
  Future<void> releaseSubmissionLock(String packageName) async {}

  Future<void> saveSubmission(String id, Map<String, Object?> data) async {
    final shots = '${data['screenshots'] ?? ''}'
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final row = <String, Object?>{
      'id': id,
      'package_name': data['packageName'],
      'name': data['name'],
      'version': data['version'],
      'version_code': data['versionCode'],
      'description': data['description'],
      'category': data['category'],
      'changelog': data['changelog'],
      'apk_url': data['apkUrl'],
      'logo': data['logo'],
      'screenshots': shots,
      'video_url': data['videoUrl'],
      'expected_release': data['expectedRelease'],
      'has_ads': data['hasAds'],
      'is_upcoming': data['isUpcoming'],
      'is_update_submission': data['isUpdateSubmission'],
      'status': 'Pending',
      'feedback': '',
      'submitted_by': data['submittedBy'],
      'submitted_by_uid': Sb.uid,
      'developer': data['developer'],
    };
    final size = '${data['size'] ?? ''}'.trim();
    try {
      await Sb.c.from('submissions').insert({...row, if (size.isNotEmpty) 'size': size});
    } on PostgrestException catch (e) {
      // Until docs/supabase_submission_size.sql has been run there is no
      // `size` column; submitting must keep working, so retry without it.
      final missing = e.code == 'PGRST204' ||
          (e.message.toLowerCase().contains('size') &&
              e.message.toLowerCase().contains('column'));
      if (size.isEmpty || !missing) rethrow;
      debugPrint('submissions.size column missing; saved without size');
      await Sb.c.from('submissions').insert(row);
    }
  }

  Future<void> deleteSubmission(String id) async {
    await Sb.c.from('submissions').delete().eq('id', id);
  }

  // ===================================================== config
  Future<Map<String, dynamic>?> _config(String key) async {
    final r = Sb.rows(
        await Sb.c.from('app_config').select('value').eq('key', key).limit(1));
    if (r.isEmpty) return null;
    final v = r.first['value'];
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  Future<MaintenanceConfig> fetchMaintenance() async {
    try {
      final m = await _config('maintenanceConfig');
      return m == null ? const MaintenanceConfig() : MaintenanceConfig.fromMap(m);
    } catch (_) {
      return const MaintenanceConfig();
    }
  }

  Stream<MaintenanceConfig> watchMaintenance() => Sb.live<MaintenanceConfig>(
        tables: const ['app_config'],
        // also checked every 45 s, so it works even if live updates are off
        poll: const Duration(seconds: 45),
        fetch: () async => await Sb.c
            .from('app_config')
            .select('value')
            .eq('key', 'maintenanceConfig')
            .limit(1),
        parse: (raw) {
          final r = Sb.rows(raw);
          if (r.isEmpty || r.first['value'] is! Map) return const MaintenanceConfig();
          return MaintenanceConfig.fromMap(r.first['value'] as Map);
        },
      );

  Future<UnityAdsConfig> fetchUnityAdsConfig() async {
    try {
      final m = await _config('unityAdsConfig');
      return m == null ? const UnityAdsConfig() : UnityAdsConfig.fromMap(m);
    } catch (_) {
      return const UnityAdsConfig();
    }
  }

  Future<void> saveTermsAgreement({
    required String id,
    required String email,
    required String name,
    String version = 'v1',
  }) async {
    await Sb.c.from('terms_agreements').upsert({
      'uid': Sb.uid.isEmpty ? id : Sb.uid,
      'user_email': email,
      'user_name': name,
      'version': version,
      'agreed_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'uid');
  }
}

/// One Realtime broadcast channel per open chat, for the "typing…" indicator.
class _TypingHub {
  final String chatId;
  final StreamController<(String, int)> _ctrl = StreamController.broadcast();
  late final RealtimeChannel _ch;
  bool _subscribed = false;

  _TypingHub(this.chatId) {
    _ch = Sb.c.channel('typing:$chatId');
    _ch.onBroadcast(
      event: 'typing',
      callback: (payload) {
        final p = payload['payload'] is Map ? payload['payload'] as Map : payload;
        final uid = '${p['uid'] ?? ''}';
        final at = int.tryParse('${p['at'] ?? 0}') ?? 0;
        if (uid.isNotEmpty) _ctrl.add((uid, at));
      },
    );
    _ch.subscribe((status, _) {
      _subscribed = status == RealtimeSubscribeStatus.subscribed;
    });
  }

  Stream<(String, int)> get stream => _ctrl.stream;

  Future<void> send(String uid) async {
    if (!_subscribed) return;
    await _ch.sendBroadcastMessage(
      event: 'typing',
      payload: {'uid': uid, 'at': DateTime.now().millisecondsSinceEpoch},
    );
  }
}
