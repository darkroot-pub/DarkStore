import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/security_api.dart';

/// Live security status of one submission. Polls the backend while something is
/// still happening (6 s), slowly while a human must decide (30 s) and stops by
/// itself once the result is final. A first failure surfaces as an error (the UI
/// offers "Try again"); later hiccups keep the last known status on screen.
final securityStatusProvider = StreamProvider.autoDispose
    .family<SecurityStatus, String>((ref, id) async* {
  var disposed = false;
  ref.onDispose(() => disposed = true);

  Future<void> wait(Duration d) async {
    final end = DateTime.now().add(d);
    while (!disposed && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  var failures = 0;
  var first = true;
  var idle = 0; // polls in a row that still say NOT_STARTED
  while (!disposed) {
    try {
      final st = await SecurityApi.status(id);
      failures = 0;
      first = false;
      if (disposed) return;
      yield st;
      if (st.state.isTerminal) return; // nothing more will change by itself
      // a submission the backend never saw (older ones) stays NOT_STARTED: stop asking
      if (st.state == SecState.notStarted && ++idle >= 5) return;
      await wait(st.state == SecState.quarantined
          ? const Duration(seconds: 30)
          : const Duration(seconds: 6));
    } on SecurityApiException catch (e) {
      failures++;
      // not found / forbidden never get better by waiting; a first failure is shown
      if (first || failures >= 5 || e.status == 404 || e.status == 403) rethrow;
      await wait(Duration(seconds: 6 + failures * 4));
    }
  }
});

/// Full developer report; refetched whenever the status changes.
final securityReportProvider =
    FutureProvider.autoDispose.family<SecurityReport, String>((ref, id) async {
  ref.watch(securityStatusProvider(id).select((v) => v.valueOrNull?.state));
  return SecurityApi.report(id);
});
