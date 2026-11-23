import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'app_error.dart';
import '../services/crash_reporter.dart';
import '../services/net_service.dart';

/// Installed once at start-up. Two jobs:
///  1. a mistake nobody caught (a failed request in the background, a bad value)
///     is logged and swallowed instead of killing the app;
///  2. if one widget fails while drawing, release builds show a small quiet
///     placeholder in its place instead of the red/grey error screen.
void installGlobalErrorHandlers() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    // keeps the normal log in debug / profile builds
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
    if (isNetworkError(details.exception)) {
      Net.reportNetworkError();
    } else {
      CrashReporter.instance.record(details.exception, details.stack);
    }
  };

  // Errors thrown outside Flutter's own callbacks (un-awaited futures, streams).
  // Returning true means "handled": the app keeps running.
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    debugPrint('Unhandled error: $error\n$stack');
    if (isNetworkError(error)) {
      Net.reportNetworkError();
    } else {
      CrashReporter.instance.record(error, stack);
    }
    return true;
  };

  if (kReleaseMode) {
    ErrorWidget.builder = (details) => const _QuietError();
  }
}

class _QuietError extends StatelessWidget {
  const _QuietError();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        color: const Color(0x14808A9A),
        child: Text(
          tr('err_widget'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF8B95A5),
            decoration: TextDecoration.none,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
