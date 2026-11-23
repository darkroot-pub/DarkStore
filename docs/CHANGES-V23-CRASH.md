# v23: "DarkStore runtime exception / is experiencing crashes"

That box is Android's own crash dialog. The app had no crash log (uncaught errors were swallowed), so the cause could not be read from the screenshot.

## What was added
- **Crash reporter** (`core/services/crash_reporter.dart`): finds out why the app ended and sends it to the new `app_crashes` table on the next start.
  - `unclean_exit`: the process vanished while the app was on screen (killed for memory or a native crash). Records the screen, memory used (MB), picture-cache size, low-memory warnings, run time and recent Dart errors.
  - `native_exception`: an Android-level crash with its stack trace, written by `MainActivity` just before the process dies.
- **Low-memory reaction**: when Android warns about low memory, the decoded-picture cache is cleared at once (the usual way to avoid being killed).
- Uncaught Dart errors are now recorded (still not shown to the user).

## Do this once
Run `docs/supabase_app_crashes.sql` in the Supabase SQL editor (creates the table; only admins can read it). Then, after the next crash on any phone: `select created_at, kind, device, app_version, screen, rss_mb, message, stack from app_crashes order by created_at desc;`

Files: new `crash_reporter.dart`; changed `error_handlers.dart`, `main.dart`, `MainActivity.kt`. Not compiled here.
