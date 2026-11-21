# DarkStore – User Panel: scroll, UI/UX, image system, premium

Copy these files over `User Panel/` (same paths). Only changed/new files are included.
NOTE: written without a Flutter SDK in my environment, so `flutter analyze` / build / tests were NOT run.
Run `flutter analyze && flutter test` first and send me any error text.

## 1. Infinite scroll -> category shelves (v2)
- Home is now made of short horizontal shelves, no giant list and no page numbers:
  banners, categories, DarkStore shelves, Orion sections, then many **"Top in <Category>"** shelves
  (mixed DarkStore -> Orion -> F-Droid, biggest categories first) and themed shelves
  (Highest rated, Tiny apps under 10 MB, Recently updated on F-Droid).
- The round arrow (or the "+N more" tile) opens a bottom sheet like the Orion bundles: source tabs,
  Top / A–Z / Rating, Premium filters, and a "Show 25 more" button (nothing loads by scrolling).
- Picking a category chip shows that category split per source.
- Games tab uses the same genre shelves. "Saved for later" shelf appears after you tap hearts.
- F-Droid / Orion load + cache systems are NOT touched.

## 1b. Banner + Recommended App Bundles (v3)
- Main banner now uses the Orion hero card style (`widgets/home_banners.dart`): a banner that targets an app
  becomes a featured-app card (icon, name, category · developer, 2 screenshots, colour from the icon, parallax);
  picture/link banners keep their admin image in the same rounded card. Peeking cards, auto-advance, pill dots.
  With no banners it shows featured DarkStore apps.
- "Recommended App Bundles" (`widgets/app_bundles.dart`): up to 20 curated bundles built from DarkStore +
  Orion + F-Droid (DarkStore Picks, Privacy Shield, Browse Freely, Chat & Calls, Watch & Stream, Music Lovers,
  Photo & Camera, Get Things Done, Passwords & 2FA, Developer Toolbox, Make It Yours, Games for Everyone,
  Maps & Travel, Money & Finance, Learn & Study, Health & Fitness, Files & Storage, Downloaders,
  Read & Write, System Boosters). A bundle appears only if it has 4+ apps. Same card as Orion; tap opens the
  list sheet. Orion's own 3-bundle row is replaced by this one.
- Bundle rules are keyword lists at the top of `app_bundles.dart` (`_defs`): easy to edit/add.

## 1c. Updates for every source + smoothness (v4)
- `widgets/updates_deck.dart` + `core/state/updates_providers.dart`: one "N updates ready" card under the main banner
  for DarkStore, Orion and F-Droid together (an app in several sources is listed once, DarkStore first).
  Tap opens the list sheet; each row opens the app page. Orion's old Orion-only card on Home is replaced by it.
- NATIVE CHANGE: `MainActivity.kt` got a `getInstalledAll` method (one call returns every installed package),
  so checking 6k+ apps no longer needs 6k platform calls. The app must be rebuilt (APK), hot reload is not enough.
- Smoothness: image-link clean-up is cached (it ran several regexes for every image on every frame/build);
  icon colour for hero cards reuses the shared image cache instead of downloading again; shelves/bundles pre-load
  images once instead of on every rebuild; "Tiny apps" sorting parses sizes once; hero banner and Saved shelf watch
  their own data so Home no longer rebuilds as a whole when the catalogue index or hearts change; lighter shadows
  on banner screenshots.

## 1d. Orion updates fix, Library for all sources, opening animation (v5)
- BUG FIXED: Orion apps never appeared in "updates ready" (Orion app ids start with `orion_`, the check compared raw ids).
  Orion updates (decided by Orion's own version rules) are now converted with `OrionDatasource.toAppModel`.
- Library: lists EVERY installed app known to DarkStore, Orion or F-Droid (updates first, then A–Z) with source
  chips (All / DarkStore / Orion / F-Droid + counts) and a source label on each row.
- `core/state/installed_snapshot.dart`: one native call lists all installed apps. Orion's installed check now uses it
  too (it was ~1,200 platform calls on the UI thread at start and at every resume = a major cause of lag).
- New opening animation (`features/splash/splash_screen.dart`, ~5.6 s, tap to skip after 1.5 s): stars + glow,
  orbit rings, 8 app tiles spiralling in, shock-wave, logo spring + light sweep, letter-by-letter "DarkStore",
  tagline, loading bar, fade into the app. One controller + one painter (cheap). Respects "remove animations".

## 1e. Background work during the opening animation (v6)
- `core/services/startup_warmup.dart`: while the intro plays (returning users with a saved login) the app starts
  DarkStore apps, banners, collections, Orion and F-Droid, reads the installed-apps list and works out updates,
  and downloads the first pictures Home shows (banner/hero shots, shelf icons) into the disk cache.
  Steps are staggered (0 / 0.7 / 1.3 / 2.6 s), each isolated with timeouts, so a slow source never blocks opening
  and the animation is not starved. A small status line under the loading bar shows the stage.
- Image cache keys now use the size bucket, so pictures warmed here are found by the screens (same cache entry).

## 1f. Orion-style images, scrolling and Settings; background loading removed (v7)
- REMOVED the opening-animation background loader (delete `lib/core/services/startup_warmup.dart` if it is still in
  your project). Nothing preloads while the splash plays and `ImageWarmer.warm` is now a no-op, like Orion.
- Image handling now follows Orion Store (`core/utils/image_cache.dart`, `widgets/smart_image.dart`):
  icons are always requested as a 256 px proxy image (one cache entry per picture, whatever size it is drawn at),
  screenshots 720 px, big art 1280 px; stage 1 proxy -> stage 2 original link (+GitHub mirrors) -> coloured monogram;
  images that fail both stages are remembered for the session (`ImageHub.dead`); icons fade in (150 ms) only when they
  come from the network, never when already in memory; no hedged/parallel requests, no host learning.
- When an app page opens, its screenshots after the first two are prefetched two at a time (Orion `prefetchShots`).
- Scrolling like Orion: only the first screenful animates in (Reveal index <= 8; shelves 0-1), everything further down
  appears as-is, so flinging never shows rows sliding in. Tiles keep the press-squash + tick.
- Settings are Orion-style (`features/settings/.../settings_screen.dart`): hub with quick toggles (Wi-Fi only, Auto
  install, Haptics, No animations) and category cards -> pages with segmented groups (28/4 dp), tonal icon circles,
  check/cross switches and selectable cards. All previous settings are kept.
- New performance + motion settings (`core/state/perf_settings.dart`): Auto / Lite / Balanced / Boost (decoded-image
  memory 60 / 120 / 220 MB, Lite also stops image fades and banner auto-advance), Haptic feedback, Disable animations
  (Reveal, fades, banner, page switch and the splash all snap). "Clear image cache" added under Downloads & storage.

## 1g. Fixes from the screen recordings (v8)
- BACK BUG (Settings): `navigation/app_router.dart` `_BackSafe` called `go('/apps')` whenever ANY back handler blocked
  the pop, so back from a Settings category jumped out of Settings. It now only acts when it blocked the pop itself.
- START-UP: `boot/boot_gate.dart` + `main.dart`: the opening animation is on screen on the very first frame; Firebase,
  Supabase, saved login and cache loading run behind it (before, they ran first = ~6 s black screen). The router's
  splash then hands over at once. Android launch background is now the same deep blue (`res/drawable*/launch_background.xml`).
- IMAGE CACHE (`core/utils/image_cache.dart`): new plain-file `ImageDisk` (no SQLite): a cached picture is found with one
  `existsSync()` and shows in the first frame; downloads run 8 at a time, newest first, and a request whose widget
  scrolled away is cancelled. Pictures are validated (image content-type, size cap), trimmed at 400 MB -> 300 MB / 60 days.
- Settings > Downloads & storage > Image cache now shows the size on disk, picture count and decoded memory.
- Settings page transitions no longer show two pages at once (old page fades out first, then the new one in).
- Home shows a layout-faithful skeleton (header, banner, categories, shelves) while loading, like Orion.

## 1h. Real back-bug fix, Orion-style Settings + Smooth motion, first-launch lag (v9)
- ROOT CAUSE of "back leaves Settings": `MainActivity` registers its own top-priority back callback and
  `PredictiveBackService._onBackInvoked` called `appRouter.pop()` directly, skipping every `PopScope`.
  It now calls `WidgetsBinding.instance.handlePopRoute()` (normal Flutter back handling), so Settings category -> hub,
  dialogs, sheets and any "press back again to exit" rule on the tabs all work. (The earlier `_BackSafe` fix stays.)
- Settings = Orion layout (`settings_screen.dart`): large title, 6 quick toggles (Wi-Fi only, Auto install, Haptics,
  Smooth motion, No animations, Boost mode), bento cards with blob shapes; tapping a card grows it into its page
  (container transform, 420 ms, reversible by back); page header with blob icon, big title, sections, footer illustration.
- "Smooth motion" (new): asks the display for its highest refresh rate (native `com.darkstore.darkroot/display`
  channel in `MainActivity.kt`; on by default; Boost mode also uses it). Saved in `PerfSettings.highRefresh`.
- First-launch lag: shelves, themed shelves and the 20 bundles are built in small slices (yield between steps) 0.35 s
  after the data sources settle, not inside a frame (the 20-bundle keyword scan alone was ~100 ms+); Orion's big
  apps.json is decoded in an isolate (`orion_catalog.dart`); Home's loading skeleton uses ONE shimmer instead of dozens;
  quiet placeholder shelves show while the real ones are being built.

## 1i. Security backend integration, status system, Submission + Profile UI (v10)
- `core/services/security_api.dart`: REST client for the DarkStore Security Backend (Firebase ID token, one automatic
  token refresh on 401, clear error messages). Address comes from `--dart-define=SECURITY_API=https://...`
  (GitHub secret `SECURITY_API`, already added to `.github/workflows/build-apk.yml`). Empty = feature off, app behaves as before.
- `core/state/security_providers.dart`: live status polling (6 s while working, 30 s while a human must decide, stops when final).
- `widgets/security_status.dart`: animated 6-step pipeline (Received, Download, Analysis, Malware scan, Review, Publish) with a
  pulsing live step, light sweep on the active line, check/cross pop-ins; status card; details sheet with the developer report
  (reasons, failed checks, signature schemes, VirusTotal gauge, permission risk, release link) and "Scan again" (backend rules apply).
- Submit screen: after saving, `POST /submissions/{id}/process`; new layout (hero, section cards, readiness ring, sticky submit bar);
  "Your submissions" are live status cards. Pending submissions the backend has never seen are started automatically (once per session).
- Profile: hero with gradient banner + avatar ring (turning gold ring for Premium), count-up stats, developer dashboard
  (Live / In review / Needs you), My apps with live security cards, grouped Orion-style action rows, staggered entrance.

## 1j. First-load architecture for Orion + F-Droid, shared shimmer, loading card (v11)
Why it froze: the heavy parts of both catalogues ran on the UI thread and all started at once.
- Orion (`data/orion/orion_catalog.dart`): cache read (multi-MB JSON + ~1,200 apps), cache write (jsonEncode), apps.json parse,
  releases/stars merge and the mirror file read/convert now all run in background isolates. An OLD cache is shown at once and
  refreshed quietly 6 s later (before, the app waited for the network); `OrionCatalog.onRefreshed` reloads the provider.
- F-Droid (`data/datasources/fdroid_datasource.dart`): the ~5,800 AppModels are built INSIDE the isolate for both the cached
  path and a fresh download (before: decoded off-thread but constructed on the UI thread).
- Staged start (`core/utils/providers.dart`): on the very first run the big F-Droid download waits for Orion to finish
  (or fail / 30 s) + 0.9 s (`fdroidGateProvider`), so the catalogues never compete with each other or the UI.
- Loading UI: `widgets/catalog_load_banner.dart` (chips for DarkStore / Orion / F-Droid: queued, downloading N MB, building the
  list, N apps, with retry on errors; folds away when done; never shown for silent refreshes) and placeholder shelves under
  the real ones while a source is still loading.
- Shimmer system (`widgets/skeleton.dart`): ONE shared animation per `SkeletonScope`; every `Skeleton` block just paints from it
  (no rebuilds). Used by the Home skeleton, shelf placeholders and big image placeholders; still in Lite / no-animations.

## 1k. Cold start analysis + New arrivals (v12)
Findings (from the code and your recordings):
1. `_boot()` ran its steps ONE AFTER THE OTHER (Firebase, then Supabase, then the saved login, then the local cache/theme/language):
   the start-up time was their SUM. Now the local work starts at once and Supabase + saved login run side by side (`main.dart`).
2. The 5.6 s opening animation played on EVERY cold start (also when opened from a notification). Now the full animation plays on the
   first start of the day; other cold starts use the last 2.2 s of it (same animation, joined at the logo moment). Set
   `kAlwaysFullIntro = true` in `splash_screen.dart` to always play it in full.
3. Orion and F-Droid started loading in the very first Home frames even when cached, so their work landed inside the entry animation.
   They now wait for the first frame + 450 ms (Orion) and for Orion + 900 ms (F-Droid), cached starts included
   (`startupIdleProvider`, `fdroidGateProvider` in `providers.dart`). DarkStore apps still show instantly from the disk cache.
4. The "Loading catalogues…" card flashed on every cached start; it now appears only when loading takes longer than 1.1 s.
5. Image memory size was set twice (boot and PerfSettings); only PerfSettings sets it now.

New: "New on DarkStore" shelf on Home (`widgets/new_arrivals.dart`): newest DarkStore apps first, big cards in the colour of each
icon with parallax, a pulsing NEW tag on the 3 newest, a peek of the first screenshot and "Added 3 days ago"; the arrow opens the
full list. `AppModel.addedAt` is filled from `created_at` of the `apps_public` view (`Sb.app`). If that view does not expose
`created_at`, the shelf falls back to apps flagged "recent". Check in Supabase: `select created_at from apps_public limit 1;`

## 1l. Start-up architecture: catalogue worker, no intro animation, direct APK links (v13)
THE PROBLEM: F-Droid (~5,800 apps) and Orion (~1,200) were loaded as full lists into the UI isolate and many providers
derived from them (index, filters, shelves, bundles, updates, installed badges). Whatever the timing, that work lands on
the UI thread.
THE FIX: the big catalogues never enter the UI isolate any more.
- `core/catalog/catalog_worker.dart`: one long-lived WORKER ISOLATE reads the disk caches, keeps both lists in its own memory
  and answers small questions: Home slice (category chips, shelves, bundles, Orion sections), pages of a shelf/bundle,
  apps by id / by installed package, updates, Orion installed badges. Only dozens of apps cross to the UI thread.
- `core/catalog/catalog_providers.dart`: the pipeline: first frame -> worker reads disk caches (Home fills at once) ->
  Orion refreshed on disk -> F-Droid refreshed on disk (`ensureCache`: network + parsing in isolates, NO models returned) ->
  worker re-reads. `homeFeedProvider(category)`, `savedAppsProvider`, status for the loading card.
- Home (`home_screen.dart`) reads only DarkStore apps + the feed; "see all" sheets read pages from the worker (25 at a time);
  updates deck, Library, saved shelf, banners, app-details lookup and Orion install badges no longer touch the big lists.
- Opening animation REMOVED (`splash_screen.dart`): a static logo screen shown only as long as start-up really takes.
- Still on the UI isolate, only when you open them: Search, Games tab, the F-Droid screen (next step: move them to the worker).
Direct APK links (`widgets/apk_link_check.dart`, used in the submit form): the same rules as the backend downloader
(https only, no credentials, public host, no web-page hosts, Drive/Dropbox/GitHub-blob share links converted to direct links,
200 MB cap), live feedback while typing, and a "Check link" button that opens the link and verifies it is a real APK
(ZIP header, size) before submitting. The stored link is the direct one.

## 1m. Memory tuning + professional UI polish (v14)
On-device testing confirmed the lag/stuck fixes hold (tabs/search respond in <300 ms, 1.7 % janky
frames, no Flutter exceptions). The remaining risk was memory: the store reached ~300 MB PSS and
was killed once by `lowmemorykiller` while backgrounded on a busy phone. This pass reduces that
footprint and tightens the visual language.

Memory:
- `core/state/perf_settings.dart`: decoded-image cache lowered from 60/120/220 MB to
  40/72/120 MB (Lite/Balanced/Boost); added `PerfSettings.listExtent()` so long lists paint a
  mode-aware 35 % / 50 % / 80 % of their old offscreen extent. All Home/Games/Orion/shelf lists
  now use it.
- `core/utils/image_cache.dart`: disk cache trim 400/300 MB -> 240/180 MB, picture age 60 -> 30 days,
  chat-avatar cache 600 -> 400 objects / 21 days.
- Remaining raw `Image.network` / `Image.memory` uses (premium card, video poster, chat photo
  preview, profile banner) now decode at bucketed sizes instead of full resolution.

UI/UX:
- Shared semantic colours in `theme/palette.dart` (`success`, `warning`, `danger`, `info`,
  `verified`, `star`); hardcoded greens/blues/golds across Profile, Search and Library replaced.
- Theme-aware search bar, section titles, app tiles and bottom-nav labels; corner tags no longer
  bleed into neighbouring cards; small meta text raised to ~12 px.
- Consistent skeleton loading on Games, Notifications and the Chat developer list instead of bare
  spinners; localized empty states for filtered games and missing developers; Notifications cards
  follow light/dark tokens; verification callout is theme-aware.

## 1q. Seven languages (v18)
Added German (de), Bengali/Bangladesh (bn), Japanese (ja) and Russian (ru) alongside
English/Nepali/Hindi. `kTranslations` is now 7 values per key (all 339 keys translated), the
language index mapping in `core/l10n/l10n.dart` resolves the new codes, voice search uses the
correct speech locale per language, and both the onboarding and Settings language pickers list
all seven options automatically. Version `6.1.5+609`.

## 1p. Onboarding back-navigation fix (v17)
Returning from a permission dialog or system settings fired the onboarding `PopScope`, which
stepped the PageView backward (Permissions → Language). System back is now a no-op during the
guide; the visible Back button remains the intentional way to move between pages.
Version `6.1.4+608`.

## 1o. Onboarding redirect fix (v16)
Fresh installs hit `GoException: redirect loop detected /login => /onboarding` because the
first-run guard let `/onboarding` fall through to the generic login redirect. The guard now
returns `null` on `/onboarding` while the flag is false; it only forwards to login/home after
the guide is finished. Version `6.1.3+607`.

## 1n. First-run setup guide (v15)
New `/onboarding` route shown once on a fresh install, between the splash and login gates:
- `core/services/onboarding_gate.dart`: synchronous first-run flag (`pref_onboarding_done`) loaded
  during boot, so the router redirect never flashes the wrong page. Installs without a saved
  flag (including upgrades) see the guide once, then it never returns.
- Four steps: welcome, language selection (English / नेपाली / हिन्दी), permission setup
  (notifications, optional background activity, install-unknown-apps shortcut) and a short
  "how to use" guide (find, download/install, manage/chat). Back/Skip/Next/Explore controls,
  page dots, themed with `Pal` tokens and localized through `kTranslations`.
- Agreement, update/event dialogs and deep links wait until onboarding is finished.

## 2. Image architecture (one pipeline for the whole app)
- `core/utils/image_cache.dart`: `ImageHub` = memory index -> disk cache (any address) -> network.
  Hedged request: if the first address is slow (3 s) the proxy/mirror starts in parallel, first one wins.
  `ImageHealth` learns slow/blocked hosts (e.g. i.ibb.co) and asks the proxy first afterwards.
  Corrupt cached files are removed and retried once. Bigger disk cache (1500 files / 30 days).
- `widgets/smart_image.dart`: new single image widget. Known images show in the first frame (no blink),
  new ones fade in, decoded at drawn size, monogram or "Tap to retry" when everything fails.
- `NetImage`, `AppIcon`, `OrionImage`, `AdaptiveShot`, banners, Games hero, notifications now all use it.
- `core/utils/image_url.dart` link clean-up: Google Drive, Dropbox, GitHub/GitLab blob pages, imgur page links,
  markdown `![](url)`, `<url>`, quotes, `&amp;`, `//host`, bare `host/path`, http->https on known hosts.

## 3. UI / animation
- Animated chips, staggered shelf entrance, spring-press tiles,
  auto-advancing banner (pauses while touched) with title overlay, skeleton loading instead of spinners.

## 4. Premium
- Saved apps (heart in the lists): free 10, Premium unlimited; "Saved for later" shelf on Home.
- Premium: Ad-free and Under 25 MB filters in the category sheets. Premium card updated.

## Files
New: widgets/smart_image.dart, widgets/category_shelves.dart, widgets/wishlist_button.dart,
     core/state/wishlist_providers.dart, test/catalog_and_image_test.dart
New (v3/v4): widgets/updates_deck.dart, core/state/updates_providers.dart, widgets/home_banners.dart, widgets/app_bundles.dart
New (v13): core/catalog/*, widgets/apk_link_check.dart; changed data/datasources/fdroid_datasource.dart, data/orion/orion_catalog.dart, core/state/updates_providers.dart, features/orion/state/orion_state.dart, features/library/.../library_screen.dart, widgets/category_shelves.dart, widgets/app_bundles.dart, widgets/catalog_load_banner.dart, widgets/home_banners.dart, boot/boot_gate.dart, features/splash/splash_screen.dart
New (v12): widgets/new_arrivals.dart; changed main.dart, splash_screen.dart, core/state/perf_settings.dart, core/utils/providers.dart, data/models/app_model.dart, data/supabase/sb.dart, widgets/catalog_load_banner.dart, home_screen.dart
New (v11): widgets/skeleton.dart, widgets/catalog_load_banner.dart; changed data/orion/orion_catalog.dart, data/datasources/fdroid_datasource.dart, core/utils/providers.dart, widgets/home_skeleton.dart, widgets/smart_image.dart, home_screen.dart
New (v10): core/services/security_api.dart, core/state/security_providers.dart, widgets/security_status.dart, .github/workflows/build-apk.yml (SECURITY_API); changed submit_app_screen.dart, profile_screen.dart
New (v8): boot/boot_gate.dart, widgets/home_skeleton.dart, res/drawable*/launch_background.xml; changed main.dart, navigation/app_router.dart
Changed (v9): core/services/predictive_back_service.dart, data/orion/orion_catalog.dart, android/.../MainActivity.kt
Changed (v5 also): features/splash/splash_screen.dart, features/library/.../library_screen.dart, features/orion/state/orion_state.dart, core/state/installed_snapshot.dart (new)
Changed (v4 also): android/.../MainActivity.kt, core/services/install_status_service.dart
Changed: core/utils/image_url.dart, core/utils/image_cache.dart, widgets/net_image.dart, widgets/app_icon.dart,
     widgets/adaptive_shot.dart, features/orion/.../orion_motion.dart, features/home/.../home_screen.dart,
     features/explore/.../explore_screen.dart, features/notifications/.../notifications_screen.dart,
     features/premium/.../premium_card.dart
