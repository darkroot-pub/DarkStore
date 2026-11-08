import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension SafeBack on BuildContext {
  /// Goes back; when there is nothing to go back to (e.g. the page was opened
  /// from a shared link) it lands on the Apps home instead of closing the app.
  void safeBack() {
    if (canPop()) {
      pop();
    } else {
      go('/apps');
    }
  }
}
