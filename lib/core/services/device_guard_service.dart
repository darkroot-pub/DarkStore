import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/supabase/sb.dart';
import 'notifier_api.dart';
import 'user_service.dart';

class DeviceGuardService {
  DeviceGuardService._();
  static final instance = DeviceGuardService._();

  /// Set when the database answers "warning" (instead of suspending yet).
  /// `{message, left}`; the app shows it once (see GuardWarningHost).
  static final ValueNotifier<Map<String, dynamic>?> warning = ValueNotifier<Map<String, dynamic>?>(null);

  String? _hash;
  bool _emulator = false;
  String _model = '';

  Future<String> deviceHash() async {
    if (_hash != null) return _hash!;
    final info = DeviceInfoPlugin();
    final android = await info.androidInfo;
    _emulator = !android.isPhysicalDevice;
    _model = '${android.brand} ${android.model}'.trim();
    // Stable-ish device fingerprint (not hardware serial — privacy)
    final raw = [
      android.id,
      android.brand,
      android.model,
      android.device,
      android.hardware,
      android.fingerprint,
    ].join('|');
    _hash = md5.convert(utf8.encode(raw)).toString();
    return _hash!;
  }

  bool get isEmulator => _emulator;

  /// Registers this phone for the signed-in account in Supabase
  /// (`register_device`): the database stores which accounts use which phone
  /// and suspends the extra accounts (fraud protection). Call after sign-in and
  /// at every start. Returns {ok, suspended, reason, accounts}.
  Future<Map<String, dynamic>> register() async {
    var res = <String, dynamic>{'ok': false};
    try {
      final h = await deviceHash();
      final u = FirebaseAuth.instance.currentUser;
      if (u == null || u.isAnonymous) return res;
      // The suspension is written on the profile row: make sure it exists.
      try {
        await UserService.instance.ensureRecord(u);
      } catch (_) {}
      // This phone's push token goes along, so the admin sees which phone has which token.
      var fcm = '';
      try {
        fcm = await FirebaseMessaging.instance
                .getToken()
                .timeout(const Duration(seconds: 6)) ??
            '';
      } catch (_) {}
      if (await Sb.waitForAuth(tries: 4)) {
        final r = await Sb.c.rpc('register_device', params: {
          'p_hash': h,
          'p_emulator': _emulator,
          'p_model': _model,
          'p_fcm': fcm,
        });
        if (r is Map) res = Map<String, dynamic>.from(r);
      }
      if (res['warning'] == true) {
        final l = res['warningsLeft'];
        warning.value = {
          'message': '${res['warningMessage'] ?? ''}',
          'left': l is num ? l.toInt() : int.tryParse('$l') ?? 0,
        };
      }
      final prefs = await SharedPreferences.getInstance();
      if (res['suspended'] == true) {
        await prefs.setBool('account_suspended', true);
        await prefs.setString('suspension_reason', '${res['reason'] ?? ''}');
      } else if (res['ok'] == true) {
        await prefs.setBool('account_suspended', false);
      }
      return res;
    } catch (e) {
      debugPrint('device register: $e');
      return {'ok': false, 'message': '$e'};
    }
  }

  /// Data for the "account suspended" page (Supabase first, old server as backup).
  Future<Map<String, dynamic>> suspensionInfo() async {
    final h = await deviceHash();
    try {
      if (await Sb.waitForAuth(tries: 2)) {
        final r = await Sb.c.rpc('suspension_info', params: {'p_hash': h});
        if (r is Map && r['ok'] == true) return Map<String, dynamic>.from(r);
      }
    } catch (e) {
      debugPrint('suspension_info: $e');
    }
    return NotifierApi.instance.suspensionInfo(h);
  }
}
