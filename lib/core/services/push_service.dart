import 'dart:async';
import 'suspension_gate.dart';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_prefs.dart';
import 'device_guard_service.dart';
import 'onboarding_gate.dart';
import 'chat_push_state.dart';
import 'update_topics.dart';
import '../../data/datasources/supabase_extra_datasource.dart';
import '../../data/supabase/sb.dart';

/// Client side of the DarkStore notifier worker.
/// - Saves FCM token → users/{uid}/fcmToken (needed for chat + targeted pushes)
/// - Subscribes to topic "all" (new apps / announcements from notifier.py)
class PushService {
  static final _fln = FlutterLocalNotificationsPlugin();
  static bool _inited = false;
  static bool _localReady = false;

  /// Set by main.dart: opens the screen a tapped notification points to.
  static void Function(Map<String, dynamic> data)? onOpen;

  /// Action id of the inline "Reply" button on chat notifications.
  static const kReplyAction = 'chat_reply';

  static const _dbUrl =
      'https://dark-store-6836d-default-rtdb.asia-southeast1.firebasedatabase.app';

  /// Same id for every notification of one chat: a new message replaces the
  /// previous one (no pile-up) and opening the chat can remove it.
  /// FNV-1a, so the value is identical in every isolate and every run.
  static int chatNotifId(String chatId) {
    var h = 0x811c9dc5;
    for (final c in 'chat:$chatId'.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0x7fffffff;
    }
    return h;
  }

  /// Removes the notification of [chatId] (called when its screen opens).
  static Future<void> cancelChat(String chatId) async {
    if (chatId.isEmpty) return;
    try {
      await _fln.cancel(chatNotifId(chatId));
    } catch (_) {}
    // Chat pushes the system drew itself (server v3.3) carry the chat id as their tag and id 0.
    try {
      await _fln.cancel(0, tag: chatId);
    } catch (_) {}
  }

  static const _channel = AndroidNotificationChannel(
    'announcements_channel',
    'Dark Store Announcements',
    description: 'New apps, updates, chat and announcements',
    importance: Importance.high,
  );

  /// Safe to call from the background isolate too.
  static Future<void> _initLocal() async {
    if (_localReady) return;
    _localReady = true;
    await _fln
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);
    await _fln.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _onResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
  }

  static void _onResponse(NotificationResponse r) {
    if (r.actionId == kReplyAction) {
      unawaited(handleReply(r));
      return;
    }
    final raw = r.payload;
    if (raw == null || raw.isEmpty) return;
    try {
      onOpen?.call(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {}
  }

  /// Sends the text typed into the notification's Reply box as a chat
  /// message. Works from the foreground AND from a background isolate (app
  /// closed), so it initialises Firebase itself and does not touch any UI.
  static Future<void> handleReply(NotificationResponse r) async {
    final text = (r.input ?? '').trim();
    Map<String, dynamic> data;
    try {
      data = Map<String, dynamic>.from(jsonDecode(r.payload ?? '{}') as Map);
    } catch (_) {
      return;
    }
    final chatId = '${data['chatId'] ?? ''}';
    if (text.isEmpty || chatId.isEmpty) return;
    final nid = r.id ?? chatNotifId(chatId);
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
        FirebaseDatabase.instance.databaseURL = _dbUrl;
      }
      await Sb.init();
      final auth = FirebaseAuth.instance;
      var me = auth.currentUser;
      me ??= await auth
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (me == null || me.isAnonymous) throw StateError('not signed in');

      var other = '${data['senderUid'] ?? ''}';
      if (other.isEmpty) {
        for (final p in chatId.split('__')) {
          if (p != me.uid) other = p;
        }
      }
      if (other.isEmpty) throw StateError('unknown chat partner');

      final ds = SupabaseExtraDatasource();
      var myName = me.displayName ?? 'User';
      var myPhoto = me.photoURL ?? '';
      try {
        final p = await ds.fetchUser(me.uid);
        if (p != null) {
          myName = p.bestName;
          if (p.profilePhotoUrl.isNotEmpty) myPhoto = p.profilePhotoUrl;
        }
      } catch (_) {}

      await ds.sendDmMessage(
        myUid: me.uid,
        myName: myName,
        myPhoto: myPhoto,
        otherUid: other,
        otherName: '${data['senderName'] ?? ''}',
        otherPhoto: '${data['senderPhoto'] ?? ''}',
        text: text,
      );
      await ds.markChatRead(me.uid, chatId);
      await _fln.cancel(nid); // also stops the "sending…" spinner
    } catch (e) {
      debugPrint('notification reply failed: $e');
      try {
        await _fln.show(
          nid,
          'Reply not sent',
          'Tap to open the chat and try again.',
          NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          payload: r.payload,
        );
      } catch (_) {}
    }
  }

  static Future<void> init() async {
    if (_inited) return;
    _inited = true;
    await _initLocal();

    // App was launched by tapping a notification that this app itself drew.
    try {
      final d = await _fln.getNotificationAppLaunchDetails();
      final p = d?.notificationResponse?.payload;
      if ((d?.didNotificationLaunchApp ?? false) && p != null && p.isNotEmpty) {
        onOpen?.call(Map<String, dynamic>.from(jsonDecode(p) as Map));
      }
    } catch (_) {}

    final messaging = FirebaseMessaging.instance;
    // During first run the onboarding guide owns the permission prompt. Asking
    // here too produced a second system dialog right after the guide asked.
    if (OnboardingGate.completed.value) {
      // Android 13+ runtime permission (both plugins, so it is never missed).
      try {
        await _fln
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      } catch (_) {}

      try {
        await messaging.requestPermission(alert: true, badge: true, sound: true);
      } catch (_) {}
    }

    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) {
      _persistFromMessage(m);
      onOpen?.call(_openData(m));
    });

    // App was opened from a notification while it was closed.
    try {
      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        await _persistFromMessage(initial);
        Future.delayed(const Duration(milliseconds: 1200),
            () => onOpen?.call(_openData(initial)));
      }
    } catch (_) {}

    try {
      await messaging.subscribeToTopic('all');
    } catch (e) {
      debugPrint('subscribeToTopic all failed: $e');
    }

    // Every app open: make sure the database holds this device's token.
    await syncToken(force: true);

    messaging.onTokenRefresh.listen((t) {
      unawaited(saveTokenForCurrentUser(t));
      unawaited(UpdateTopics.onTokenRefreshed()); // a new token has no topic subscriptions yet
    });
  }

  static Map<String, dynamic> _openData(RemoteMessage m) =>
      Map<String, dynamic>.from(m.data);

  /// Call after Google / email sign-in so the notifier can reach this device.
  static Future<void> onSignedIn() async {
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.subscribeToTopic('all');
    } catch (e) {
      debugPrint('PushService.onSignedIn: $e');
    }
    await syncToken(force: true);
  }

  static DateTime _lastSync = DateTime(2000);

  /// Saves the current FCM token to users/{uid} (partial update, never wipes
  /// other fields). Called on every app start, every time the app comes back
  /// to the foreground, and whenever a real account becomes signed in, so a
  /// user never has to log out and in again to get push. Retries when the
  /// token is not ready yet (slow start / no network).
  static Future<void> syncToken({bool force = false}) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.isAnonymous) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSync) < const Duration(seconds: 20)) return;
    _lastSync = now;
    for (var i = 0; i < 4; i++) {
      try {
        final t = await FirebaseMessaging.instance.getToken();
        if (t != null && t.isNotEmpty) {
          await saveTokenForCurrentUser(t);
          return;
        }
      } catch (e) {
        debugPrint('FCM token try ${i + 1}: $e');
      }
      await Future.delayed(Duration(seconds: 2 * (i + 1)));
    }
  }

  static Future<void> saveTokenForCurrentUser(String? token) async {
    if (token == null || token.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    try {
      await FirebaseDatabase.instance.ref('users/${user.uid}').update({
        'fcmToken': token,
        'fcmTokenUpdatedAt': ServerValue.timestamp,
      });
      try {
        await Sb.c.from('user_private').upsert({
          'uid': user.uid,
          'fcm_token': token,
          'fcm_token_updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'uid');
        unawaited(DeviceGuardService.instance.register()); // keeps the phone's token in the admin device list
      } catch (_) {}
      debugPrint('Saved FCM token for ${user.uid}');
    } catch (e) {
      debugPrint('save FCM token failed: $e');
    }
  }

  /// Per-type switches from Settings › Notifications.
  static Future<bool> _allowed(Map<String, dynamic> data) async {
    final t = '${data['type'] ?? ''}'.toLowerCase();
    final p = AppPrefs.instance;
    if (t == 'auction') return true; // "you won" / "banner is live" are personal, not an announcement
    if (t.contains('chat') || t.contains('message')) return p.notifyChat();
    if (t.contains('update')) return p.notifyUpdates();
    if (t.contains('submission') || t.contains('review') ||
        t.contains('status') || t.contains('suspen')) {
      return p.notifySubmissions();
    }
    if (t.contains('new') || t == 'app') return p.notifyNewApps();
    return p.notifyAnnouncements();
  }

  static Future<void> _show(RemoteMessage message) async {
    final data = Map<String, dynamic>.from(message.data);
    final title =
        message.notification?.title ?? data['title'] ?? 'Dark Store';
    final bodyN = message.notification?.body ?? data['message'] ?? '';
    final chatBody = data['body'];
    final body = '$bodyN'.isNotEmpty ? '$bodyN' : '${chatBody ?? ''}';
    final chatId = '${data['chatId'] ?? ''}';
    final isChat = '${data['type']}'.toLowerCase() == 'chat' && chatId.isNotEmpty;
    // The person is reading this very conversation: no notification.
    if (isChat && ChatPushState.isViewing(chatId)) return;
    final shownTitle = data['type'] == 'chat'
        ? '${data['senderName'] ?? title}'
        : '$title';
    await _fln.show(
      isChat ? chatNotifId(chatId) : message.hashCode & 0x7fffffff,
      shownTitle,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(body),
          actions: isChat
              ? const <AndroidNotificationAction>[
                  AndroidNotificationAction(
                    kReplyAction,
                    'Reply',
                    inputs: <AndroidNotificationActionInput>[
                      AndroidNotificationActionInput(label: 'Write a reply…'),
                    ],
                    cancelNotification: false,
                  ),
                ]
              : null,
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  /// Settings › Notifications › "Send a test notification". Draws one on THIS phone through the same channel the
  /// real pushes use, ignoring the per-type switches. It answers one question: can this phone show a Dark Store
  /// notification at all? (No = system permission is off or the channel is muted.)
  static Future<bool> showTestNotification() async {
    try {
      await _initLocal();
      final enabled = await _fln
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.areNotificationsEnabled();
      if (enabled == false) return false;
      await _fln.show(
        0x7e57,
        'Dark Store',
        'Notifications work on this phone.',
        NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('test notification failed: $e');
      return false;
    }
  }

  static Future<void> _onForeground(RemoteMessage message) async {
    await _persistFromMessage(message);
    if (!await _allowed(message.data)) return;
    await _show(message);
  }

  /// Runs in a background isolate. Data-only pushes (chat, announcements)
  /// are NOT drawn by Android, so they have to be shown here; messages that
  /// carry a `notification` block are already shown by the system.
  static Future<void> handleBackground(RemoteMessage message) async {
    await _persistFromMessage(message);
    if (message.notification != null) return;
    if (!await _allowed(message.data)) return;
    await _initLocal();
    await _show(message);
  }

  static Future<void> _persistFromMessage(RemoteMessage message) async {
    final data = message.data;
    final type = data['type'] ?? 'announcement';
    // Chat messages belong to the Chat tab, never to the Notifications list.
    if (type == 'chat') return;
    if (SuspensionGate.isSuspensionNotice(type, data['title'] ?? message.notification?.title)) {
      unawaited(SuspensionGate.check());
      return;
    }
    // Skip pure chat from local notice list if desired — still store as notice
    final id = (data['id'] != null && data['id']!.isNotEmpty)
        ? data['id']!
        : (type == 'chat'
            ? 'chat_${data['chatId']}_${DateTime.now().millisecondsSinceEpoch}'
            : 'ntc_${DateTime.now().millisecondsSinceEpoch}');
    final notice = {
      'id': id,
      'title': data['title'] ??
          data['senderName'] ??
          message.notification?.title ??
          'Dark Store',
      'message': data['message'] ??
          data['body'] ??
          message.notification?.body ??
          '',
      'imageUrl': data['imageUrl'] ?? data['bannerUrl'] ?? data['senderPhoto'] ?? '',
      'targetAppId': data['targetAppId'] ?? data['chatId'] ?? 'all',
      'timestamp': int.tryParse('${data['timestamp'] ?? ''}') ??
          DateTime.now().millisecondsSinceEpoch,
      'type': type,
      'isRead': false,
    };
    final prefs = await SharedPreferences.getInstance();
    final list = _decodeNotices(prefs.getString('local_notices'));
    if (list.any((e) => e['id'] == id)) return;
    list.insert(0, notice);
    await prefs.setString(
        'local_notices', jsonEncode(list.take(100).toList()));
  }

  static Future<List<Map<String, dynamic>>> localNotices() async {
    final prefs = await SharedPreferences.getInstance();
    return _decodeNotices(prefs.getString('local_notices'))
        .where((m) =>
            m['type'] != 'chat' &&
            !'${m['id']}'.startsWith('chat_') &&
            !SuspensionGate.isSuspensionNotice('${m['type']}', '${m['title']}'))
        .toList();
  }

  /// A truncated or older-format cache must never crash the notification
  /// screen or the background handler — treat it as an empty list instead.
  static List<Map<String, dynamic>> _decodeNotices(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}

/// Entry point for notification buttons pressed while the app is not in the
/// foreground (Android starts a background isolate for it).
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse r) async {
  if (r.actionId == PushService.kReplyAction) {
    await PushService.handleReply(r);
  }
}
