import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../navigation/app_router.dart';
import '../../widgets/agreement_screen.dart';
import 'onboarding_gate.dart';
import 'terms_service.dart';

/// Shows the Terms & Community Agreement AFTER sign-in / sign-up (and on a later start
/// whenever this account has not accepted the current text yet).
///
/// * acceptance is remembered per account, on the phone and in `terms_agreements`
/// * an account that already accepted the same text (e.g. on another phone) is not asked again
/// * the page is required: Accept, or leave the app
/// * the question never blocks the sign-in itself: it appears on top of the first screen
class AgreementGate {
  AgreementGate._();

  static Future<void>? _inflight;
  static String _doneFor = '';

  /// Forget the "already accepted" memo (call on sign-out).
  static void reset() => _doneFor = '';

  /// Runs the check once at a time; later callers join the running one.
  static Future<void> run() => _inflight ??= _run().whenComplete(() => _inflight = null);

  static Future<void> _run() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.isAnonymous || _doneFor == user.uid) return;
      final uid = user.uid;
      final terms = TermsService();

      // Wait until the first-run guide is finished and a real screen is showing;
      // otherwise the required terms page would cover the onboarding flow.
      for (var i = 0; i < 600; i++) {
        final loc = appRouter.routeInformationProvider.value.uri.path;
        if (OnboardingGate.completed.value &&
            loc != '/splash' &&
            loc != '/' &&
            loc != '/onboarding' &&
            loc != '/login') {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      // Still on the guide/login after the wait? Never cover it with the
      // required agreement; it will be checked again after the next sign-in.
      final gated = const {'/', '/splash', '/onboarding', '/login'};
      if (gated.contains(appRouter.routeInformationProvider.value.uri.path) ||
          !OnboardingGate.completed.value) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));

      // Retry any acceptance whose server write failed on a previous launch.
      await terms.retryPendingAcceptance();

      // Fast path: this account accepted the saved text -> no waiting for the network.
      final cached = await terms.cachedPolicy();
      if (cached != null && !await terms.needsAcceptanceFor(uid, cached)) {
        _doneFor = uid;
        unawaited(terms.fetchPolicy());
        return;
      }
      final policy = await terms.fetchPolicy();
      if (!await terms.needsAcceptanceFor(uid, policy)) {
        _doneFor = uid;
        return;
      }
      // Accepted before on another phone?
      if (await terms.acceptedOnServer(uid, policy)) {
        await terms.rememberFor(uid, policy);
        _doneFor = uid;
        return;
      }
      final ctx = rootNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      if (FirebaseAuth.instance.currentUser?.uid != uid) return; // signed out meanwhile
      final ok = await showAgreement(ctx, policy: policy, required: true);
      if (ok) {
        _doneFor = uid;
        await terms.acceptFor(uid, policy,
            email: user.email ?? '', name: user.displayName ?? '');
      }
    } catch (e) {
      debugPrint('AgreementGate: $e');
    }
  }
}
