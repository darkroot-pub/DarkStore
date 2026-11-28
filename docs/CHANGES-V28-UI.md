# v28 — Premium review card, compact source switcher, automatic link check, offline-safe submit

Nothing here was compiled or run (no Dart SDK where it was written). Before using it:

    flutter pub get && flutter analyze && flutter test

No new packages, no database change, no new translation keys beyond `rv_premium` (already in all 7 languages).

## 1. Premium reviewer card — `review_widgets.dart`
- Premium reviews get a gold border and soft gold shadow, a thin gold strip on top, a gold-ringed avatar
  and a "Premium" pill (`DsPill` + `Icons.workspace_premium_rounded`).
- Normal reviews keep a quiet card. Both show stars, date and a green "verified" label, then a divider above the actions.
- `rv_premium` added to `translations.dart` (en, ne, hi, de, bn, ja, ru).

## 2. Source switcher — `home_source_bar.dart`
- DarkStore / Orion / F-Droid is now one compact pill (38 dp segments) instead of three big cards.
- The active segment is filled with the accent; the others are quiet. The icon is dropped on narrow segments.
- Each segment has a screen-reader label with its count. `SourceSectionHeader` and `SourceDisabledCard` are unchanged.

## 3. Submit / update link — `apk_link_check.dart`
- The "Check link" / "Check again" button and the "this share link will be turned into…" box are gone.
- The link is opened automatically: ~0.12 s after a paste, ~0.65 s after typing stops. Only the first bytes are read.
- Live status box: **Checking your link…** → **Link works · 12.4 MB · host** (green) /
  **This link is not working** + reason (red) / **Could not check this link right now** (amber, no internet or timeout).
  Failures show a small **Try again**. A converted share link (Drive / Dropbox / GitHub blob) is noted inside the box.
- Only the newest check can write its result, so pasting a second link never shows the first one's answer.
- The size field is still filled from the real size when it is empty.
- Testable: `ApkLinkPanel(prober: …, onState: …)`; new `test/apk_link_panel_test.dart` (8 widget tests).

## 4. Offline-safe submitting — `submit_app_screen.dart`, `apk_reader_card.dart`
- The link check above never calls the DarkStore security server, so it works while that server is down.
- If the server cannot be reached (no answer, timeout, HTTP 5xx) the auto-fill card says
  "Auto-fill is paused" with a cloud-off icon, says the fields can be filled by hand and the developer can still submit,
  and offers **Try again**. Automatic reading pauses for 45 s after a failure so it does not hammer a down server; the button never waits.
- Submission never depended on the scanner and still does not. If `SecurityApi.process` fails the message now says the
  check will start by itself when the scanner is back (the backend's intake worker picks up Pending submissions).
- A 4xx from the server (for example "bad link") is still shown as the server's own sentence, not as "offline".

## Not changed
No Supabase or backend change. Strings in the submit screen stay English like the rest of that screen.
