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
