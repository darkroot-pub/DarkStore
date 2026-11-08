import 'package:firebase_auth/firebase_auth.dart';
import '../../data/supabase/sb.dart';
import 'user_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/providers.dart';

/// One switch for "this signed-in account is suspended". While it is on, the router sends every
/// screen to the dedicated /suspended page. It is fed by the live `users/{uid}/isSuspended` value
/// (admin or security-check suspensions), by a one-time check at start-up / sign-in, and by the
/// device guard's answer at sign-in.
class SuspensionGate {
  SuspensionGate._();
  static final ValueNotifier<bool> suspended = ValueNotifier(false);

  static void set(bool v) {
    if (suspended.value != v) suspended.value = v;
  }

  /// One read so a suspended account never sees the home screen even for a moment.
  static Future<void> checking = Future.value();

  static Future<void> check() => checking = _check();

  static Future<void> _check() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.isAnonymous) {
      set(false);
      return;
    }
    try {
      final v = await UserService.instance
          .isSuspended(u.uid)
          .timeout(const Duration(milliseconds: 2500));
      set(v);
    } catch (_) {/* offline: the live stream decides later */}
  }

  /// A "your account was suspended" push belongs on the suspended page, not in the notice list.
  static bool isSuspensionNotice(String? type, String? title) {
    final t = (title ?? '').toLowerCase();
    return (type ?? '').toLowerCase().contains('suspend') || (t.contains('account') && t.contains('suspended'));
  }
}

final suspendedProvider = StreamProvider<bool>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null || u.isAnonymous) return Stream.value(false);
  return Sb.live<bool>(
    tables: const ['users'],
    fetch: () async => await Sb.c
        .from('users')
        .select('is_suspended')
        .eq('uid', u.uid)
        .limit(1),
    parse: (raw) {
      final r = Sb.rows(raw);
      return r.isNotEmpty && r.first['is_suspended'] == true;
    },
  );
});
