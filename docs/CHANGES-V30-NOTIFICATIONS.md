# App v30 (6.1.6+610) - notifications

* Settings > Notifications: new **Send a test notification** row. It draws a notification on this phone through the same
  channel real pushes use. If you do not see it, the cause is on the phone (system notification permission, muted
  channel, battery limits) - not the server. The row below it ("blocked") appears when Android notifications are off.
* Opening a chat now also removes a chat notification that Android drew by itself (server v3.3 sends those with the chat
  id as their tag).
* Works together with notifier v3.3, which sends pushes that Android shows even when the app is closed.
* Includes v29 (update-topic subscriptions) and v28 (UI).

Not compiled or run here (no Dart SDK in the build sandbox): run `flutter pub get && flutter analyze && flutter test`.
The four new strings (`n_test`, `n_test_s`, `n_test_btn`, `n_test_ok`) have all 7 languages; non-English text was written
without a native-speaker review.
