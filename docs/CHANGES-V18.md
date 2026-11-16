# v18 – APK-link-first submit, report fixes, smoother start

NOT COMPILED here (no Flutter SDK in the sandbox): run `flutter analyze` / build once.

## Submit page
* The **Download / APK link** section is now first. Paste the link and the form fills itself:
  app name, package, version name, version code and size (only EMPTY or still-default fields are
  filled; "Use all values from the APK" overwrites).
* A card shows what the APK says: size, minimum Android, signature valid/invalid, permission risk,
  every permission sorted high > medium (ordinary ones behind "Show N ordinary permissions") with
  a plain explanation, risky combinations, and warnings (debug build, bad signature, old target SDK,
  update with the wrong package or a version code that is not higher).
* Needs the new backend route `POST /api/v1/apk/inspect` (backend zip v18). Old backend / no
  `SECURITY_API` = the card is hidden or says "fill by hand"; nothing else changes.

## Security report
* The details bottom sheet used a DraggableScrollableSheet inside a modal sheet: it could be left
  half-open ("minimized") with an empty, endlessly scrollable area. Now one plain scroll view that
  is only as tall as its content (max 90%), with safe-area padding.
* Report page lists use clamping overscroll (no stretch/blank bounce).

## Startup
* The saved-login snapshot (local storage) is read while Firebase initialises, not after it.
  (The rest of start-up was already parallel.)

## Backend
* `app/api/inspect.py`: authenticated, 6 requests/min/user, max 3 downloads at once, same
  SSRF-guarded downloader, file deleted straight away, nothing stored. Registered in `main.py`.
