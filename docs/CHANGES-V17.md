# Store app v17: better search, better reviews, remote "app box" design

## Search
- New engine (`core/search/search_engine.dart`): every word must match; name, developer, package, category and
  (optionally) description; prefix and initials matching; typo tolerance; admin synonym groups; ranking by name match;
  duplicates by package merged. All of it is switched by the admin (Search tab).
- New screen: filter sheet (sort, minimum rating, category, no ads, hide installed), matched letters highlighted,
  "Installed" marker, "N results" with a sort menu, "Did you mean" and "Clear filters" when nothing is found.
- Before typing: Trending searches (admin's words + what many people search), recent searches with a remove button per
  item, and "Suggested for you".
- Searches are logged quietly (word + result count only, rate limited) so the admin can see what is missing.

## Reviews
- Helpful votes, public developer replies (only the app's owner), report a review (auto-hide after N reports),
  "Installed" badge, filters (stars, with text, installed only), sorting (helpful / newest / highest / lowest),
  paging ("show more"), edit and delete your own review, length rules and "installed only" from the admin.
- Counters, replies and hidden state are protected in the database; the app cannot forge them.
- Note: the "installed" flag is set by the app when the review is written, so treat it as a soft signal.

## App box (remote card design)
- `AppTileCard` reads `appBoxUiConfig`: width, grid columns, icon size/shape, corner radius, colour/gradient, border,
  shadow, name size/weight/colour/lines, alignment, rating style, NEW/HOT/TOP label. With no config (or OFF) the
  original card and the original 136 px shelf / 3-column grid are used unchanged.

## Install
1. The database parts are already applied. The SQL is in `docs/supabase_reviews_search.sql` and
   `docs/supabase_approve_after_reject.sql` (safe to run again).
2. Copy the files over the project, run `flutter pub get`, `flutter analyze`, `flutter test`.
3. Not compiled here (no Flutter SDK): please run `flutter analyze` and send me anything it reports.

New: `core/search/*`, `core/state/search_provider.dart`, `data/models/{search_config,review_config,app_box_config}.dart`,
`features/app_details/presentation/widgets/review_widgets.dart`, `test/search_engine_test.dart`.
Changed: `search_screen.dart`, `store_scaffold.dart` (AppTileCard), `paged_catalog.dart`, `home_screen.dart`,
`suggestion_shelf.dart`, `app_details_screen.dart`, review model/datasource/repository, `providers.dart`,
`announce_provider.dart`, `translations.dart` (EN/NE/HI).
