import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../../data/supabase/sb.dart';
import 'device_guard_service.dart';

/// Works with the DarkStore notifier worker:
/// - Saves FCM token to users/{uid}/fcmToken
/// - Subscribes to topic "all" for new apps / announcements
class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final _messaging = FirebaseMessaging.instance;
  final _db = FirebaseDatabase.instance;

  Future<void> init() async {
    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      // Topic used by notifier.py for broadcast pushes
      await _messaging.subscribeToTopic('all');

      final token = await _messaging.getToken();
      debugPrint('FCM token: ${token?.substring(0, 12)}…');
      await _saveToken(token);

      _messaging.onTokenRefresh.listen(_saveToken);

      FirebaseMessaging.onMessage.listen((msg) {
        debugPrint('FCM foreground: ${msg.notification?.title} ${msg.data}');
      });
    } catch (e) {
      debugPrint('NotificationService.init failed: $e');
    }
  }

  Future<void> _saveToken(String? token) async {
    if (token == null || token.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    try {
      await _db.ref('users/${user.uid}/fcmToken').set(token);
      // also in Supabase (private table, only the owner can read it)
      try {
        await Sb.c.from('user_private').upsert({
          'uid': user.uid,
          'fcm_token': token,
          'fcm_token_updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'uid');
        unawaited(DeviceGuardService.instance.register()); // keeps the phone's token in the admin device list
      } catch (_) {}
    } catch (e) {
      debugPrint('save FCM token failed: $e');
    }
  }

  /// Call after successful Google / email sign-in.
  Future<void> onUserSignedIn() async {
    try {
      await _messaging.subscribeToTopic('all');
      await _saveToken(await _messaging.getToken());
    } catch (e) {
      debugPrint('onUserSignedIn notifications: $e');
    }
  }
}
