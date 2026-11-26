# user_store v27 — UI / UX upgrade

Baseline: v26 (full screen, scheduled maintenance for everyone, publish guide, 7 languages, premium,
Orion / F-Droid catalogue). Nothing in the database, Supabase config keys, auth, notifier, security
backend or website was changed, and no v26 feature was removed or weakened.

## Read this first — what was and was not verified

* **No Dart / Flutter SDK was available** while this was written. **Nothing was compiled, analysed
  or run**: not `flutter analyze`, not `flutter test`, not on a device. The only mechanical check
  done is a bracket-balance script on every edited file.
* Names, signatures and APIs were checked by reading the code, not by a compiler. Expect that
  `flutter analyze` may report a few small things (an unused import, a missing import).
  Please run, in the project root:

  ```
  flutter pub get
  flutter analyze
  flutter test
  ```

  and send me the output if anything fails; I will fix it from the exact message.
* No screenshots were taken, so every "after" below is from the code, not from a screen.
* The path `/storage/emulated/0/Project/user_store` is not reachable from here. The work was done on
  the copy of the project in the session; replace your `lib/`, `test/` and `docs/` with this zip.

## Audit (v26) — what was wrong

| Area | Finding |
| --- | --- |
| Theme | Light theme hand-written; dark theme a bare `ColorScheme.fromSeed`; `main.dart` patched both with `copyWith`, so buttons, fields and chips differed by mode. |
| Tokens | About 34 different font sizes, 24 different corner radii, spacing typed inline everywhere. |
| Contrast | White text on the raw teal `#00A8C5` is only about 3:1 (needs 4.5:1). Light-mode `textTertiary` was 2.9:1, `navInactive` 2.6:1. Orange `#FF9800` with white text 2.2:1. |
| Touch targets | Header icon buttons 40dp, Games filter pills 34–40dp, notice button about 32dp. |
| Text size | 19 text styles below 11 sp (9, 9.5, 10, 10.5). |
| States | Empty and error views were a grey icon plus a sentence; the Orion "No apps found" and the Submit "No submissions yet" were hard-coded English. |
| Accessibility | Header, settings and profile buttons had no spoken name; section titles were not headings; the maintenance countdown was a candidate for repeated announcements. |
| Dark first | New installs started in light. |

## What changed

### 1. Design tokens — `lib/theme/palette.dart`
* `PalSet` + `Pal.light / night / oled` hold every surface and text colour once. All old `Pal`
  getters still exist.
* Contrast helpers: `Pal.contrast`, `darkenFor`, `lightenFor`, `accentFill` (the accent darkened
  only as far as white text needs 4.5:1), `accentText` (the accent as text, 4.5:1 on the surface of
  the current mode), `accentTextFor`, `fillFor`.
* Tokens: `Sp` (4-point spacing), `Rd` (radii), `El` (card shadow in light, hairline in dark),
  `Hit.min = 48`, `Mo` (durations and curves), `Ty` (display 28, headline 22, title 18,
  subtitle 15, body 14, small 12.5, label 13, caption 11.5).
* Light `sub` and `mute` and dark `mute` were darkened/lightened to reach 4.5:1 on their surfaces.

### 2. One Material 3 theme builder — `lib/theme/app_theme.dart`, `lib/main.dart`
* `AppTheme.build(brightness, amoled, accentId)` makes light, dark and OLED from the same
  `PalSet`s (cached; the Premium accent is passed in). `AppTheme.light/dark/amoled` and
  `AppColors` still exist for old code.
* Full `ColorScheme`, a `TextTheme` on the type scale, and component themes: app bar, card,
  filled / elevated / outlined / text buttons (all at least 48dp, radius 14), FAB, input fields
  (radius 16, 3:1 border, 2dp focus ring), chips (pill, tonal when selected), navigation bar, tabs,
  dialog, bottom sheet (28dp, drag handle), floating snack bar, list tile, switch, checkbox, radio,
  progress, divider, popup menu, tooltip, scrollbar, text selection.
* `main.dart` now builds both themes through `AppTheme.build` (no stale `Pal.dark` read); the
  `withProDialogs` call and the separate page-transition constant are gone because the builder
  covers both (`withProDialogs` still exists for code that wants it).
* **Dark-first:** a NEW install starts in dark. An install that already finished onboarding and has
  no saved theme keeps light, and the chosen default is saved on first read so it can never flip
  later. Anyone who picked a theme keeps it.

### 3. Shared kit and states — `lib/widgets/ui_kit.dart`, `error_view.dart`
* `DsIconBadge`, `DsEmptyState`, `DsPill`, `DsCard`, `DsSpinner`, `DsFadeIn` (opacity + 8dp
  translate only; off when the system asks for reduced motion).
* `EmptyView` keeps its old API (`message`, `icon`) and now draws `DsEmptyState`, with optional
  `title`, `actionLabel`, `onAction`. All existing empty lists get the new look.
* `ErrorView` keeps its API: tonal icon colour by kind (network = accent, auth/denied = amber,
  otherwise red), filled 48dp Retry, auto-retry on reconnect unchanged, announced as a live region.

### 4. Screens
| Screen / widget | Before → after |
| --- | --- |
| Home header | 40dp icon buttons with no names → 48dp targets with spoken names (Notifications, Settings, Profile, Search apps); brand text uses the readable accent. |
| Section titles | Plain row → heading semantics, token spacing, "See all: <title>" spoken label, 48dp "More". |
| App tile cards | Heavy tint gradient and 10 sp tag → calmer tint, 10.5 sp tag on the contrast-safe fill. |
| Games | Filter pills 34–40dp, white on light teal → 48dp pills, white on contrast fill / tinted pills with readable accent text, token motion, empty state with icon. |
| Orion / F-Droid | Hard-coded "No apps found" icon + text → localised `DsEmptyState` inside a `ListView`, so pull-to-refresh still works. |
| Search | Empty and "no results" with a grey icon → tonal badge; accent text/borders readable; field icon spacing. |
| Submit | Hard-coded "No submissions yet." → localised tonal empty state. |
| App details / referral / developer / report sheet | Orange Buy button (2.2:1), ink button that would be dark-on-dark in dark mode, red-accent button (3:1) → fixed pairs, all at least 4.5:1. |
| Library, notifications, chat, profile, settings, onboarding, agreement | Accent text/icons on surfaces → `accentText`; white-on-accent fills → `accentFill`; settings section titles are headings; switches / checkboxes use the contrast fill. Their layouts are unchanged. |
| Maintenance page | Plain text → token layout, tonal icon, card for the return time, localised copy, countdown kept out of the screen-reader tree. Scheduling logic untouched. |
| Publish-guide notice | 32dp button, hard-coded tooltip → 48dp target, localised "Dismiss", contrast fill. Dismiss-key logic untouched. |
| Dialogs (`AppDialog`) | Accent / red buttons with white text → contrast fills; 48dp buttons; tokens. |

### 5. Global passes (mechanical)
* Every text style below 11 sp raised to 11 sp (19 places).
* Every `backgroundColor: Pal.accent` on buttons → `Pal.accentFill` (all white-text fills).
* Every `TextStyle(color: Pal.accent)` → `Pal.accentText` (19 places); `activeColor: Pal.accent` →
  `Pal.accentFill`.
* `AppColors.textSecondary / textTertiary / navInactive` raised to pass 4.5:1 on white.

### 6. New copy (`kTranslations`, all 7 columns)
`ui_settings`, `ui_search_apps`, `ui_see_all_x`, `ui_nomatch_title`, `ui_nomatch_hint`,
`ui_dismiss`, `ui_sub_none`, `maint_back`, `maint_in`, `maint_auto`, `maint_soon`.
These translations are machine-written; a native speaker should review ne, hi, bn, ja, ru, de.

### 7. Tests — `test/theme_v27_test.dart` (written, **not run**)
Contrast of ink/sub/mute on every surface, white-on-fill and accent-text contrast for the default
and all six Premium accents in light, dark and OLED, token order, 48dp buttons in the built themes,
OLED background and theme caching, the first-run theme rule, `EmptyView`/`DsEmptyState`/`DsPill`/
`DsCard` widget tests, and a check that every new translation key has 7 non-blank columns with
matching `%s` placeholders. Existing tests are untouched.

## Performance
No new packages. Theme objects are cached and rebuilt only when mode or accent changes (as before).
New widgets are small and `const`-friendly; the only animation is a single 320 ms fade/translate on
state views. No provider was changed, so no list rebuilds more often than in v26.

## Not done (so you are not surprised)
* **Profile, Library list rows, chat bubbles, onboarding and sign-in** got the contrast / colour
  fixes above but **not** a layout redesign.
* The maintenance date still uses English day/month abbreviations (`Wed 25 Nov`); only the sentences
  are translated.
* Light-mode `mute` text on the pale blue page gradient is about 3.9:1 (it is 5:1 on cards). Text on
  the gradient itself mostly uses `sub` (5.2:1); a few small grey captions may still be under 4.5:1
  there.
* Custom Premium colours can be any colour; the helpers darken/lighten them, but a very unusual
  colour may change noticeably in filled buttons.
* No golden tests, no screenshots, no device run.

## Files changed
Theme: `lib/theme/palette.dart`, `lib/theme/app_theme.dart`, `lib/main.dart`,
`lib/core/services/app_prefs.dart`.
New: `lib/widgets/ui_kit.dart`, `test/theme_v27_test.dart`, this document.
Widgets: `store_scaffold`, `error_view`, `app_dialog`, `maintenance_screen`, `publish_guide_notice`,
`category_shelves`, `ds_app_row`, `home_source_bar`, `new_arrivals`, `security_status`,
`apk_reader_card`, `html_text`, `report_app_sheet`, `agreement_screen`.
Screens: home, explore (Games), orion store / sections, search, submit, security report, app
details (+ extras, release card, reviews), library, notifications, chat (screen, conversation,
thread, avatar), profile (+ edit sheet), settings, referral, developer profile, collection,
onboarding, email verification, publish guide, premium card.
Strings: `lib/core/l10n/translations.dart`.
