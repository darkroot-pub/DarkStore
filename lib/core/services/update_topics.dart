import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What to subscribe to and what to drop, given the topics wanted and the ones already done.
@immutable
class TopicPlan {
  final Set<String> subscribe;
  final Set<String> unsubscribe;
  const TopicPlan(this.subscribe, this.unsubscribe);
  bool get isEmpty => subscribe.isEmpty && unsubscribe.isEmpty;
}

/// Applies a [TopicPlan] through injected calls, so the rules can be tested without Firebase.
/// A topic is recorded as done ONLY after the call worked: a failed call is tried again next time.
class UpdateTopicSync {
  UpdateTopicSync({
    required this.subscribe,
    required this.unsubscribe,
    required this.load,
    required this.save,
  });

  final Future<void> Function(String topic) subscribe;
  final Future<void> Function(String topic) unsubscribe;
  final Future<Set<String>> Function() load;
  final Future<void> Function(Set<String> done) save;

  Future<void> apply(Set<String> wanted) async {
    final current = await load();
    final plan = UpdateTopics.plan(wanted, current);
    if (plan.isEmpty) return;
    final done = {...current};
    for (final t in plan.subscribe) {
      try {
        await subscribe(t);
        done.add(t);
      } catch (e) {
        debugPrint('update topic subscribe failed ($t): $e');
      }
    }
    for (final t in plan.unsubscribe) {
      try {
        await unsubscribe(t);
        done.remove(t);
      } catch (e) {
        debugPrint('update topic unsubscribe failed ($t): $e');
      }
    }
    if (!setEquals(done, current)) await save(done);
  }
}

/// Update pushes ("Update available: X") are sent by the notifier to the FCM topic of that one app,
/// `app_<package with dots as underscores>`. A phone only receives them if it is subscribed, so this keeps
/// the phone subscribed to the topic of every DarkStore app that is installed on it (and drops the topic
/// when the app is uninstalled or the user turns update notifications off).
class UpdateTopics {
  UpdateTopics._();

  /// FCM allows 2000 topics per phone; a phone never has this many DarkStore apps.
  static const int maxTopics = 300;
  static const _kDone = 'fcm_update_topics';
  static const _kAt = 'fcm_update_topics_at';

  /// Checked at most this often (an unchanged set costs nothing: no network).
  static const Duration minGap = Duration(minutes: 15);

  static final RegExp _valid = RegExp(r'^[a-zA-Z0-9\-_.~%]{1,900}$');

  /// MUST match notifier.py: "app_" + package.replace(".", "_").
  static String topicFor(String packageName) => 'app_${packageName.trim().replaceAll('.', '_')}';

  /// The topics for these packages: valid names only, no duplicates, capped.
  static Set<String> wantedFor(Iterable<String> packages) {
    final out = <String>{};
    for (final p in packages) {
      if (p.trim().isEmpty) continue;
      final t = topicFor(p);
      if (_valid.hasMatch(t)) out.add(t);
      if (out.length >= maxTopics) break;
    }
    return out;
  }

  static TopicPlan plan(Set<String> wanted, Set<String> current) =>
      TopicPlan(wanted.difference(current), current.difference(wanted));

  static Set<String>? _lastWanted;

  static UpdateTopicSync _fcm() => UpdateTopicSync(
        subscribe: (t) => FirebaseMessaging.instance.subscribeToTopic(t),
        unsubscribe: (t) => FirebaseMessaging.instance.unsubscribeFromTopic(t),
        load: () async {
          final p = await SharedPreferences.getInstance();
          return (p.getStringList(_kDone) ?? const <String>[]).toSet();
        },
        save: (s) async {
          final p = await SharedPreferences.getInstance();
          await p.setStringList(_kDone, s.toList()..sort());
        },
      );

  /// Brings the phone's subscriptions in line with [installedPackages] (DarkStore apps only).
  /// [enabled] false (update notifications switched off) drops every update topic.
  /// Never throws: push is a convenience and must not break the app.
  static Future<void> sync(Iterable<String> installedPackages, {required bool enabled, bool force = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = prefs.getInt(_kAt) ?? 0;
      final wanted = enabled ? wantedFor(installedPackages) : <String>{};
      final prev = _lastWanted;
      _lastWanted = wanted;
      if (!force && now - last < minGap.inMilliseconds && (prev == null || setEquals(wanted, prev))) return;
      await prefs.setInt(_kAt, now);
      await _fcm().apply(wanted);
    } catch (e) {
      debugPrint('UpdateTopics.sync: $e');
    }
  }

  /// A new FCM token has no subscriptions: forget what was "done" and subscribe again.
  static Future<void> onTokenRefreshed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDone);
      final w = _lastWanted;
      if (w != null && w.isNotEmpty) await _fcm().apply(w);
    } catch (e) {
      debugPrint('UpdateTopics.onTokenRefreshed: $e');
    }
  }
}
