import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../navigation/app_router.dart';

/// Service to handle Android predictive back gesture.
/// Communicates with native Android via MethodChannel.
class PredictiveBackService {
  static const MethodChannel _channel = MethodChannel(
    'com.darkstore.darkroot/back_gesture',
  );

  static bool _isHandlingBack = false;

  /// Initialize the service and set up method call handlers.
  static Future<void> init() async {
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  /// Handle method calls from native Android.
  static Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onBackStarted':
        return _onBackStarted(call.arguments);
      case 'onBackProgressed':
        return _onBackProgressed(call.arguments);
      case 'onBackCancelled':
        return _onBackCancelled();
      case 'onBackInvoked':
        return _onBackInvoked();
      default:
        return null;
    }
  }

  /// Called when user starts the back swipe gesture.
  static Future<void> _onBackStarted(Map<dynamic, dynamic>? args) async {
    if (_isHandlingBack) return;
    _isHandlingBack = true;

    // Check if we can go back in the router
    if (appRouter.canPop()) {
      // Notify Flutter that back gesture started
      // You can trigger custom animations here if needed
    }
  }

  /// Called continuously during the back swipe (progress 0.0 to 1.0).
  static Future<void> _onBackProgressed(Map<dynamic, dynamic>? args) async {
    if (!_isHandlingBack) return;

    final progress = args?['progress'] as double? ?? 0.0;
    // final touchX = args?['touchX'] as double? ?? 0.0;
    // final touchY = args?['touchY'] as double? ?? 0.0;
    // final swipeEdge = args?['swipeEdge'] as int? ?? 0;

    // You can use progress to drive custom animations
    // For now, go_router handles the predictive animation automatically
    // when using MaterialApp.router with proper setup
  }

  /// Called when user cancels the back gesture (releases without completing).
  static Future<void> _onBackCancelled() async {
    _isHandlingBack = false;
    // Reset any custom animations
  }

  /// Called when user completes the back gesture.
  static Future<void> _onBackInvoked() async {
    _isHandlingBack = false;

    // Go through Flutter's normal back handling (Navigator.maybePop), so every
    // PopScope is respected: Settings category -> hub, the "press back again to
    // exit" on the main tabs, dialogs, sheets. The old direct appRouter.pop()
    // skipped all of that and closed the whole page.
    await WidgetsBinding.instance.handlePopRoute();
  }

  /// Check if currently handling a back gesture.
  static bool get isHandlingBack => _isHandlingBack;
}