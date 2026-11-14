# v13 – error handling, offline mode, resilience (store app)

## What people see now
- **No internet**: a slim bar at the top ("No internet connection · showing saved data"). Saved apps/lists keep showing. When the internet returns the bar turns green ("Back online"), then slides away, and every live list refreshes by itself.
- **Plain-language errors** instead of raw text. Every failure is sorted into: no internet, server not answering, too slow, server problem, session expired, not allowed, not found, too many requests, rule/invalid input, phone storage, unreadable data, cancelled, other. Each has a title, a sentence on what to do, and a matching icon, in English / Nepali / Hindi.
- **Error screens** (`ErrorView.from(error, onRetry: ...)`): Retry button, a small "Details" section with copy (for support), and an automatic retry when the internet comes back.
- **Snackbars/toasts** that used to print `$e` now use `friendly(e)`.
- **Live lists** (`Sb.live`): 20 s timeout (no endless spinner), saved data stays on screen when a refresh fails, retry backs off 4 → 8 → 16 → 30 s, and reconnect refreshes at once.
- **Crash safety**: errors nobody caught are logged instead of closing the app; a widget that fails to draw shows a quiet placeholder in release builds.
- **Start-up failure** screen shows a real reason ("No internet connection" / "Something went wrong") with Retry.

## Never blocks you
Offline detection only informs. It never stops a button; if it cannot tell, it assumes online.

## New files
`lib/core/services/net_service.dart`, `lib/core/errors/app_error.dart`, `lib/core/errors/error_handlers.dart`, `lib/widgets/offline_banner.dart`
## Changed
`main.dart`, `boot/boot_gate.dart`, `data/supabase/sb.dart`, `widgets/error_view.dart`, `widgets/update_dialog.dart`, `core/l10n/translations.dart` (+37 keys), and the screens that showed raw errors.

## Use in new code
```dart
try { ... } catch (e) { toast(friendly(e)); }
error: (e, _) => ErrorView.from(e, onRetry: () => ref.invalidate(xProvider)),
```
Not compiled here (no Flutter SDK): if CI reports an error, send the first `Error:` line.
