# v25 – app box, rank badge, Games, Profile

**Not compiled** (no Dart SDK where this was written). Run `flutter analyze` and `flutter test` first.

## Profile
- The "Data sources" card is gone from Profile. Choosing sources stays in the first-run guide and in Settings.

## Rank badge (`lib/widgets/rank_badge.dart`)
- The round numbered dot is replaced by a metallic corner tab: gold 1, silver 2, bronze 3, slate 4+.
- Drawn in code. No image asset: nothing to download, nothing to cache, sharp on every screen and in dark mode.
- Sits flush in the card's top-left corner (clipped by the card), so it no longer covers the app icon.
- Screen readers hear "Rank n, <name>".
- To remove ranks instead: delete `ranked: true` in `home_screen.dart` (Most Popular shelf). Nothing else changes.

## App box (`AppTileCard`, built-in look only; the admin "App box" settings still win when set)
- Soft tint behind the icon fading into the card colour.
- Icon: lighter shadow plus a hairline ring so white icons stay defined.
- Apps with no icon (e.g. "Picsart Premium", "Mayalu AI") show a coloured letter tile (`AppMonogram`, stable colour per name) instead of the grey robot. The card name is now also passed to `AppIcon`, so a failed download shows the same letter tile.
- Card size and shelf height are unchanged.

## Games tab
- Header: accent icon chip, title, game count, round search button.
- Featured carousel: neighbours scale down, dots show the position, frosted genre and rating labels, stronger bottom gradient.
- Filter rows: new pills (solid accent for All/Popular/New/Top, soft tint for genres), 40/34 px tall.
- Genre shelves: icons get a shadow and a small rating chip.

## Files
`widgets/rank_badge.dart` (new), `widgets/app_icon.dart` (+`AppMonogram`), `widgets/store_scaffold.dart`, `widgets/category_shelves.dart`, `features/explore/.../explore_screen.dart`, `features/profile/.../profile_screen.dart`, `test/rank_badge_test.dart` (new).
