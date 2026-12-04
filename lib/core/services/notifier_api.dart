import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Client for the DarkStore notifier worker (referral, device, suspension).
class NotifierApi {
  NotifierApi._();
  static final instance = NotifierApi._();

  static const defaultBaseUrl = 'https://darkstore.bot-keep.xyz';
  static const _trusted = ['bot-keep.xyz', 'wisp.uno'];

  String baseUrl = defaultBaseUrl;

  DateTime _baseAt = DateTime(2000);

  Future<void> refreshBaseUrl() async {
    // The server address almost never changes: read it at most every 10 minutes, not on every request.
    if (DateTime.now().difference(_baseAt) < const Duration(minutes: 10)) return;
    _baseAt = DateTime.now();
    try {
      final snap =
          await FirebaseDatabase.instance.ref('notifierConfig/baseUrl').get();
      final v = snap.value?.toString().trim().replaceAll('"', '') ?? '';
      final cleaned = v.replaceAll(RegExp(r'/+$'), '');
      if (_isTrusted(cleaned)) {
        baseUrl = cleaned;
      }
    } catch (e) {
      debugPrint('refreshBaseUrl: $e');
    }
  }

  bool _isTrusted(String url) {
    try {
      final u = Uri.parse(url);
      if (u.scheme != 'https' || u.host.isEmpty) return false;
      final host = u.host.toLowerCase();
      return _trusted.any((s) => host == s || host.endsWith('.$s'));
    } catch (_) {
      return false;
    }
  }

  Future<String?> _idToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return user.getIdToken();
  }

  /// [onStage] is told, as each real step finishes: `connect` (server address ready), `auth` (sign-in token ready),
  /// `read` (the server answered). A loading screen can show true progress from these instead of guessing.
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    void Function(String stage)? onStage,
  }) async {
    await refreshBaseUrl();
    onStage?.call('connect');
    final token = await _idToken();
    if (token == null) {
      return {'ok': false, 'message': 'Please sign in.'};
    }
    onStage?.call('auth');
    final uri = Uri.parse('$baseUrl$path');
    try {
      final res = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
      onStage?.call('read');
      final map = jsonDecode(res.body);
      if (map is Map<String, dynamic>) return map;
      return {'ok': false, 'message': 'Bad server response'};
    } catch (e) {
      return {'ok': false, 'message': '$e'};
    }
  }

  Future<Map<String, dynamic>> referralMe(String deviceHash) =>
      post('/referral/me', {'deviceHash': deviceHash});

  Future<Map<String, dynamic>> referralRedeem(
          String code, String deviceHash) =>
      post('/referral/redeem', {'code': code, 'deviceHash': deviceHash});

  Future<Map<String, dynamic>> referralClaim(String deviceHash) =>
      post('/referral/claim', {'deviceHash': deviceHash});

  Future<Map<String, dynamic>> deviceRegister(
    String deviceHash, {
    bool emulator = false,
  }) =>
      post('/device/register', {
        'deviceHash': deviceHash,
        'emulator': emulator,
      });

  Future<Map<String, dynamic>> suspensionInfo(String deviceHash) =>
      post('/account/suspension-info', {'deviceHash': deviceHash});
}
