import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auction_models.dart';

/// The real steps of opening the auction page, in order. Each one is set only when it has really finished.
enum LoadStep { starting, connected, signedIn, answered, ready }

/// True progress of the page load, from the events of the real request (not a timer that pretends).
///
///  0 %   started
///  15 %  the server address is ready
///  30 %  your sign-in is checked
///  85 %  the auction server answered (this is the long wait; it cannot be measured while it runs)
///  100 % the answer was read and the page is ready
class AuctionLoadProgress extends ValueNotifier<LoadStep> {
  AuctionLoadProgress._() : super(LoadStep.ready);
  static final instance = AuctionLoadProgress._();

  DateTime startedAt = DateTime.now();

  static const _percent = [0, 15, 30, 85, 100];
  int get percent => _percent[value.index];

  void begin() {
    startedAt = DateTime.now();
    value = LoadStep.starting;
  }

  /// Called with the stage names of `NotifierApi.post(onStage: ...)`.
  void stage(String name) {
    final next = switch (name) {
      'connect' => LoadStep.connected,
      'auth' => LoadStep.signedIn,
      'read' => LoadStep.answered,
      _ => null,
    };
    if (next != null && next.index > value.index) value = next;
  }

  void finish() => value = LoadStep.ready;
}

/// The last good answer, kept on the phone per account, so the page can open at once and refresh behind it.
class AuctionCache {
  AuctionCache._();
  static const _maxAge = Duration(hours: 12);

  static String get _key => 'auction_state_v1_${FirebaseAuth.instance.currentUser?.uid ?? 'anon'}';

  static Future<void> save(Map<String, dynamic> serverMap) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'map': serverMap}));
    } catch (_) {}
  }

  /// The saved page, or null when there is none, it is too old, or it cannot be read.
  static Future<AuctionState?> read() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw == null || raw.isEmpty) return null;
      final j = jsonDecode(raw);
      if (j is! Map || j['map'] is! Map) return null;
      final at = DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt());
      final age = DateTime.now().difference(at);
      if (age > _maxAge || age.isNegative) return null;
      final s = AuctionState.fromMap(Map<String, dynamic>.from(j['map'] as Map), age: age, savedAt: at);
      return s.ok ? s : null;
    } catch (_) {
      return null;
    }
  }
}

/// "just now", "2 min ago", "3 h ago".
String agoText(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes < 1 ? 1 : d.inMinutes} min ago';
  if (d.inHours < 48) return '${d.inHours} h ago';
  return '${d.inDays} days ago';
}
