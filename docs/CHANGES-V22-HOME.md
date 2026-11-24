# Home: DarkStore page redesign (v22)

## Removed
- **"All" tab.** The source bar is now **DarkStore | Orion | F-Droid**. Home opens on DarkStore. The mixed "Browse every catalogue" section is gone (the `HomeSource.all` value no longer exists).
- **The Orion-style block at the end of the DarkStore page**: "Recommended App Bundles", "Top in Tools", "Top in Games", "Highest rated on DarkStore" and the other generated shelves. The catalogue worker no longer builds them for DarkStore (less CPU too). Orion and F-Droid pages keep their own shelves.

## New DarkStore page (top to bottom)
Hero banner -> source bar -> updates -> Explore categories -> DarkStore header -> collections -> saved -> new arrivals -> suggestions (for you / because / trending) -> recommended -> popular -> coming soon -> free/recent -> **All apps**.

**All apps** (new, `widgets/ds_app_row.dart`): every public DarkStore app of the picked category, with a sort switch **Newest / Top rated / A-Z**. Each app is a card with a big icon, name, NEW / HOT / TOP tag, developer, rating pill, category / size / version chips, the save heart and a Get button. It is a lazy list (only visible cards are built); the first cards fade in one after another.

## Files
New: `lib/widgets/ds_app_row.dart`. Changed: `features/home/.../home_screen.dart`, `widgets/home_source_bar.dart`, `core/state/source_settings.dart`, `core/catalog/catalog_worker.dart`.

Not compiled here: run `flutter analyze` / build and report any error.

## v22.1: source choice, cleaner Home, nicer cards
- **Source bar only when needed.** Home shows the DarkStore | Orion | F-Droid switch only if Orion and/or F-Droid is ON in Settings, and lists only the sources that are on. With only DarkStore on there is no switch at all. If a source is switched off while its tab is open, Home goes back to DarkStore.
- **Banner carousel in every section** (DarkStore, Orion, F-Droid): it sits above the source bar and no longer disappears.
- **Choose your data sources**: a new page in the first-run guide (after Language) and a "Data sources" card in the Profile tab (`widgets/data_sources_picker.dart`). DarkStore is always on; Orion and F-Droid are switches with logos. A note under them warns that Orion/F-Droid can cause lag or crashes on phones with little memory (green note when only DarkStore is on, amber otherwise, stronger for F-Droid).
- **App cards** (`AppTileCard`, used by all shelves): icon with a soft shadow, hairline card edge, size/category/reason shown as a small pill, rating as a star pill. Cards the admin styled in the App box designer keep the admin's look. "Most Popular" shows rank badges 1, 2, 3...
- **Shelf titles** have a small accent bar.
- Files: new `widgets/data_sources_picker.dart`; changed `home_screen.dart`, `home_source_bar.dart`, `store_scaffold.dart`, `onboarding_screen.dart`, `profile_screen.dart`, `test/home_source_test.dart`.
