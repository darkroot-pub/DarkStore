# v29 — "Update available" pushes can now reach users

Not compiled or run (no Dart SDK where it was written). Run `flutter pub get && flutter analyze && flutter test`.
No new packages, no database change, no backend change.

## The problem
The notifier sends "Update available: X" (and app-specific announcements) to the FCM topic
`app_<package with dots as underscores>`. The app only ever subscribed to the topic `all`, so no phone received them.
Every app version I could check (original upload through v28) behaves the same.

## The fix
- `lib/core/services/update_topics.dart` (new): keeps the phone subscribed to the topic of every DarkStore app that is
  installed on it, and drops the topic when the app is uninstalled or "Update notifications" is switched off.
  * Topic name: `app_` + package with `.` replaced by `_` (must match `notifier.py`).
  * Only successful calls are remembered; a failed one is retried at the next sync.
  * An unchanged set does nothing (no network). Checked at most every 15 minutes.
  * A new FCM token (reinstall / token refresh) forgets the saved set and subscribes again.
  * Capped at 300 topics (FCM allows 2000 per phone).
- `lib/main.dart`: first sync 25 s after start (so the phone-wide package scan never competes with start-up), then each
  time the app returns to the front. Uses the existing `installedSnapshotProvider` and `appsProvider`; F-Droid and Orion
  apps are not included (they are not announced by the notifier).
- `lib/core/services/push_service.dart`: a refreshed token also re-subscribes the update topics.
- `test/update_topics_test.dart` (new): topic names, filtering and cap, subscribe/unsubscribe plan, failure retry, no-op.

## What this does not fix
- Users with no saved push token still get nothing that is sent to one person (chat, approvals, suspension).
  52 of 122 users had none when checked on 28 Nov.
- Phones that block background notifications (battery or autostart limits) can still drop pushes.
- It only helps users who install this version; older builds keep the old behaviour.
