import 'package:flutter/foundation.dart';

/// Disposes a controller that belonged to a dialog or sheet.
///
/// A dialog's TextField is still on screen while the route plays its exit animation,
/// which starts *after* `await showDialog(...)` returns. Disposing the controller
/// right away makes that last frame use a dead controller ("used after being
/// disposed"). Waiting past the animation is the safe way to release it.
void disposeLater(ChangeNotifier controller) {
  Future<void>.delayed(const Duration(milliseconds: 400), controller.dispose);
}
