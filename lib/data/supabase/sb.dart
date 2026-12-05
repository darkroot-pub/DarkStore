import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../core/cache/cache_store.dart';
import '../../core/errors/app_error.dart' show isNetworkError;
import '../../core/services/net_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The store's data lives in Supabase (Postgres). LOGIN stays on Firebase Auth:
/// every request carries the Firebase ID token, and the database identifies the
/// user by that token's `sub` (= Firebase uid). See supabase/README.md.
class Sb {
  Sb._();

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool _ready = false;
  static bool get configured => _url.isNotEmpty && _key.isNotEmpty;

  static Future<void> init() async {
    if (_ready) return;
    if (!configured) {
      throw StateError(
          'SUPABASE_URL / SUPABASE_ANON_KEY missing (--dart-define in the build).');
    }
    await Supabase.initialize(
      url: _url,
      anonKey: _key,
      accessToken: _firebaseToken,
    );
    _ready = true;
    // Firebase tokens last 1 h: hand every new one to Realtime, otherwise live
    // updates (chat, inbox) silently stop after an hour.
    FirebaseAuth.instance.idTokenChanges().listen((_) async {
      try {
        c.realtime.setAuth(await _firebaseToken());
      } catch (_) {}
    });
  }

  static SupabaseClient get c => Supabase.instance.client;

  // ---- instant local refresh -------------------------------------------------
  // Realtime can be late (or silent, e.g. channel joined before the login was
  // ready). After the app itself writes to a table it calls [notify], and every
  // live stream watching that table re-reads at once: edits show immediately.
  static final StreamController<String> _local =
      StreamController<String>.broadcast();
  static void notify(String table) {
    if (!_local.isClosed) _local.add(table);
  }

  /// uid of the signed-in Firebase user ('' when nobody).
  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  // ---- Firebase ID token -> Supabase -------------------------------------
  static bool _hasRole(String? jwt) {
    try {
      final parts = jwt!.split('.');
      final json = utf8
          .decode(base64Url.decode(base64Url.normalize(parts[1])));
      return (jsonDecode(json) as Map)['role'] == 'authenticated';
    } catch (_) {
      return false;
    }
  }

  /// Supabase Edge Function that puts `role = authenticated` on the caller's
  /// Firebase account (supabase/functions/ensure-firebase-role/index.ts).
  static String get _claimUrl => '$_url/functions/v1/ensure-firebase-role';

  static Future<bool>? _claimInFlight;
  static DateTime _claimFailedAt = DateTime(2000);

  /// Asks the server to add the claim now (new accounts would otherwise wait
  /// for the sign-up trigger, and every request meanwhile runs as `anon` ->
  /// "permission denied"). One request at a time, short pause after a failure.
  static Future<bool> _requestClaim(String idToken) {
    if (DateTime.now().difference(_claimFailedAt) < const Duration(seconds: 5)) {
      return Future.value(false);
    }
    return _claimInFlight ??= () async {
      try {
        final r = await http
            .post(Uri.parse(_claimUrl),
                headers: {
              'apikey': _key,
              'Authorization': 'Bearer $_key',
              'x-firebase-token': idToken,
            })
            .timeout(const Duration(seconds: 10));
        if (r.statusCode == 200) return true;
        debugPrint('ensure-firebase-role HTTP ${r.statusCode}');
      } catch (e) {
        debugPrint('ensure-firebase-role failed: $e');
      }
      _claimFailedAt = DateTime.now();
      return false;
    }()
        .whenComplete(() => _claimInFlight = null);
  }

  static Future<String?> _firebaseToken() async {
    var u = FirebaseAuth.instance.currentUser;
    // Cold start: Firebase may still be loading the saved login — wait briefly
    // instead of asking the database as a stranger (that failed + retried 4 s later).
    if (u == null) {
      try {
        u = await FirebaseAuth.instance
            .authStateChanges()
            .firstWhere((x) => x != null)
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        return null;
      }
    }
    if (u == null) return null;
    try {
      var t = await u.getIdToken();
      if (_hasRole(t)) return t;
      // The token has no `role` claim yet (new account, or an old account that
      // never got it): set it on the server right now, then fetch a fresh token.
      if (t != null && await _requestClaim(t)) {
        t = await u.getIdToken(true);
        if (_hasRole(t)) return t;
      }
      // Fallback: the sign-up trigger may just have finished.
      t = await u.getIdToken(true);
      return _hasRole(t) ? t : null;
    } catch (_) {
      return null;
    }
  }

  /// Completes once requests are sent as the signed-in user (token carries the
  /// claim). Returns false if that is still not the case after [tries] attempts.
  static Future<bool> waitForAuth({int tries = 6}) async {
    if (FirebaseAuth.instance.currentUser == null) return false;
    for (var i = 0; i < tries; i++) {
      if (await _firebaseToken() != null) return true;
      await Future<void>.delayed(Duration(milliseconds: 600 * (i + 1)));
    }
    return false;
  }

  // ---- helpers -------------------------------------------------------------
  static List<Map<String, dynamic>> rows(dynamic r) =>
      (r as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  /// A stream that emits [parse]d data now and again after every change in any
  /// of [tables] (Realtime), optionally also every [poll]. When [cacheKey] is
  /// given, the last answer is kept on the phone and shown instantly next time.
  static Stream<T> live<T>({
    required List<String> tables,
    required Future<Object> Function() fetch,
    required T Function(Object raw) parse,
    String? cacheKey,
    Duration debounce = const Duration(milliseconds: 400),
    Duration? poll,
    List<String>? localTables, // defaults to [tables]
  }) {
    late StreamController<T> ctrl;
    final channels = <RealtimeChannel>[];
    Timer? deb;
    Timer? pt;
    var closed = false;
    var gotData = false;
    Timer? retry;
    StreamSubscription<String>? localSub;

    var errorSent = false;
    var failures = 0;
    StreamSubscription<void>? netSub;

    Future<void> run() async {
      try {
        // A request that never answers must not leave a spinner forever.
        final raw = await fetch().timeout(const Duration(seconds: 20));
        if (closed) return;
        gotData = true;
        errorSent = false;
        failures = 0;
        retry?.cancel();
        Net.reportSuccess();
        ctrl.add(parse(raw));
        if (cacheKey != null) {
          unawaited(CacheStore.write('live_$cacheKey', raw));
        }
      } catch (e) {
        debugPrint('Sb.live error: $e');
        if (closed) return;
        if (isNetworkError(e)) Net.reportNetworkError();
        // Saved data stays on screen; only a screen with nothing to show gets the
        // error (once, not every retry, so it does not flicker).
        if (!gotData && !errorSent) {
          errorSent = true;
          ctrl.addError(e);
        }
        // Keep trying (bad signal, token not ready yet ...), a little slower each
        // time, so the first answer replaces the error without the user doing
        // anything. Coming back online retries at once (see netSub below).
        failures++;
        final secs = failures <= 1 ? 4 : failures == 2 ? 8 : failures == 3 ? 16 : 30;
        retry?.cancel();
        retry = Timer(Duration(seconds: secs), run);
      }
    }

    void schedule() {
      deb?.cancel();
      deb = Timer(debounce, run);
    }

    ctrl = StreamController<T>(
      onListen: () async {
        if (cacheKey != null) {
          try {
            // last answer from disk/memory: shown at once, refreshed right after
            final cached = await CacheStore.read('live_$cacheKey');
            if (cached != null && !closed) {
              gotData = true;
              ctrl.add(parse(cached));
            }
          } catch (_) {}
        }
        unawaited(run());
        // The internet just came back: refresh now instead of waiting for the timer.
        netSub = Net.reconnected.listen((_) {
          retry?.cancel();
          deb?.cancel();
          deb = Timer(const Duration(milliseconds: 300), run);
        });
        final watch = {...tables, ...?localTables};
        if (watch.isNotEmpty) {
          localSub = _local.stream.where(watch.contains).listen((_) {
            // our own write: refresh right away (no debounce wait)
            deb?.cancel();
            deb = Timer(const Duration(milliseconds: 60), run);
          });
        }
        // Realtime must join with the signed-in user's token, otherwise row
        // level security hides every change from it.
        if (tables.isNotEmpty) {
          try {
            final t = await _firebaseToken();
            if (t != null) c.realtime.setAuth(t);
          } catch (_) {}
        }
        for (final t in tables) {
          final ch = c.channel('live_${t}_${DateTime.now().microsecondsSinceEpoch}');
          ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: t,
            callback: (_) => schedule(),
          );
          ch.subscribe();
          channels.add(ch);
        }
        if (poll != null) pt = Timer.periodic(poll, (_) => run());
      },
      onCancel: () async {
        closed = true;
        await netSub?.cancel();
        await localSub?.cancel();
        retry?.cancel();
        deb?.cancel();
        pt?.cancel();
        for (final ch in channels) {
          try {
            await c.removeChannel(ch);
          } catch (_) {}
        }
      },
    );
    return ctrl.stream;
  }

  // ---- row -> the maps the existing models already understand ---------------
  static String s(dynamic v) => v == null ? '' : '$v';
  static int ms(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    return DateTime.tryParse('$v')?.millisecondsSinceEpoch ?? 0;
  }

  /// True when [createdAt] (ISO text) is at most [days] days before now. No date at all means not new.
  static bool _addedWithinDays(dynamic createdAt, int days) {
    final t = createdAt == null ? null : DateTime.tryParse('$createdAt');
    if (t == null) return false;
    return DateTime.now().difference(t).inDays < days;
  }

  static Map<String, dynamic> app(Map<String, dynamic> r) => {
        'id': r['id'],
        'name': s(r['name']),
        'packageName': s(r['package_name']),
        'version': s(r['version']),
        'versionCode': r['version_code'] ?? 0,
        'description': s(r['description']),
        'category': s(r['category']),
        'changelog': s(r['changelog']),
        'apkUrl': s(r['apk_url']),
        'logo': s(r['logo']),
        'screenshots': ((r['screenshots'] as List?) ?? const []).join(','),
        'videoUrl': s(r['video_url']),
        'expectedRelease': s(r['expected_release']),
        'size': s(r['size']),
        'price': s(r['price']),
        'rating': s(r['rating']),
        'reportsJson': s(r['reports_json']),
        'versionHistoryJson': jsonEncode(r['version_history'] ?? const []),
        'submittedBy': s(r['submitted_by']),
        'ownerUid': s(r['owner_uid']),
        // read live from users.dev_name by the apps_public view
        'developer': s(r['developer_name']).isNotEmpty
            ? s(r['developer_name'])
            : s(r['developer']),
        'hasAds': r['has_ads'] == true,
        'isApproved': r['is_approved'] == true,
        'isFeatured': r['is_featured'] == true,
        'isPopular': r['is_popular'] == true,
        'isPremium': r['is_premium'] == true,
        // "NEW" only for an app added in the last 7 days. The stored flag is true for almost every app, so on its
        // own it labelled the whole store "NEW"; now it can only hide the tag (admin switch), never keep it past a week.
        'isRecent': r['is_recent'] == true && _addedWithinDays(r['created_at'], 7),
        'isUpcoming': r['is_upcoming'] == true,
        'isSuspended': r['is_suspended'] == true,
        'suspensionReason': s(r['suspension_reason']),
        'isOnHold': r['is_on_hold'] == true,
        'holdReason': s(r['hold_reason']),
        'holdAt': ms(r['hold_at']),
        // when the app was added (the apps_public view carries created_at)
        'addedAt': ms(r['created_at']),
        'downloads': r['download_count'] ?? 0,
        'showDownloads': r['show_downloads'] != false,
      };

  static Map<String, dynamic> user(Map<String, dynamic> r) => {
        'uid': s(r['uid']),
        'email': s(r['email']),
        'displayName': s(r['display_name']),
        'userName': s(r['user_name']),
        'devName': s(r['dev_name']),
        'devBio': s(r['dev_bio']),
        'devLocation': s(r['dev_location']),
        'devGithub': s(r['dev_github']),
        'devWebsite': s(r['dev_website']),
        'profilePhotoUrl': s(r['profile_photo_url']),
        'role': r['role'] != null
            ? s(r['role'])
            : (r['is_admin'] == true ? 'admin' : 'user'),
        'isDeveloper': r['is_developer'] == true,
        'isPremiumMember': r['is_premium_member'] == true,
        'isEmailVerified': r['is_email_verified'] != false,
        'isSuspended': r['is_suspended'] == true,
        'createdAt': ms(r['created_at']),
      };

  static Map<String, dynamic> submission(Map<String, dynamic> r) => {
        'id': s(r['id']),
        'name': s(r['name']),
        'packageName': s(r['package_name']),
        'version': s(r['version']),
        'versionCode': r['version_code'] ?? 0,
        'description': s(r['description']),
        'category': s(r['category']),
        'changelog': s(r['changelog']),
        'apkUrl': s(r['apk_url']),
        'logo': s(r['logo']),
        'screenshots': ((r['screenshots'] as List?) ?? const []).join(','),
        'videoUrl': s(r['video_url']),
        'expectedRelease': s(r['expected_release']),
        'size': s(r['size']),
        'hasAds': r['has_ads'] == true,
        'isUpcoming': r['is_upcoming'] == true,
        'isUpdateSubmission': r['is_update_submission'] == true,
        'status': s(r['status']),
        'feedback': s(r['feedback']),
        'submittedBy': s(r['submitted_by']),
        'developer': s(r['developer']),
        'createdAt': ms(r['created_at']),
      };

  static Map<String, dynamic> message(Map<String, dynamic> r,
          {bool global = false}) =>
      {
        'id': s(r['id']),
        'senderId': s(r['sender_id']),
        'text': s(r['text']),
        'imageUrl': s(r['image_url']),
        'timestamp': ms(r['created_at']),
        if (global && s(r['sender_name']).isNotEmpty)
          'senderName': s(r['sender_name']),
        if (global && s(r['sender_photo']).isNotEmpty)
          'senderPhoto': s(r['sender_photo']),
        'replyToId': s(r['reply_to_id']),
        'replyToText': s(r['reply_to_text']),
        'replyToName': s(r['reply_to_name']),
        'reactions': r['reactions'] is Map ? r['reactions'] : const {},
        'edited': r['edited'] == true,
        'editedAt': ms(r['edited_at']),
        'deleted': r['deleted'] == true,
      };
}
