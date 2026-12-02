# v34 - Wishlist page, ads for other sources, hidden apps

## Wishlist
The heart on app rows and the "Saved for later" shelf already existed; there was no page for the list. Now:
* **Heart button next to the Home search bar**, with the number of saved apps on it. It opens the new **Wishlist** page.
* **Wishlist page** (`/wishlist`): your saved apps, newest first, in the same card as the "All apps" list. Swipe a card to the left to
  remove it (Undo in the bar). Menu > Clear all (with Undo). "3 of 10 saved" for free members, "Get unlimited" near the limit.
  A saved DarkStore app that was taken down gets a small note with a Remove button. Apps of other sources are never removed
  automatically (they come back when their source is switched on or has finished loading).
* **Heart on the app details page** (top right, next to report and share).
* **Profile > Wishlist** row (shows how many are saved).
* Saving shows "Saved for later - View".
* The list still lives on the phone (no database, no extra requests).

## Rewarded ads for Orion / F-Droid apps (admin switch)
* The admin can switch ads ON per source (admin app > Other sources). OFF = installs freely, as before.
* ON: the lock badge, the Unlock sheet and the download check treat that source's apps like Ads-ON apps; one ad unlocks that one app.
* Needs notifier v3.6.0. See `CHANGES-V360-SOURCE-ADS.md` in the notifier zip.
* `gateFor` is unchanged; `gateForConfig`, `effectiveAdsConfig`, `sourceOfId` are new (`unlock_service.dart`).

## Hidden apps (admin list)
* The admin can hide chosen Orion / F-Droid apps by package name or store id. They disappear from Home, lists, search, details and wishlists.
* Where: the catalogue worker drops them when it loads (`catalog_worker.dart`), and the Orion storefront provider filters the same list.
* Saved on the phone, so a hidden app stays hidden offline. When the admin changes the list, the catalogue is re-read once.
* DarkStore's own apps are never affected.

## Files
New: `core/catalog/blocklist.dart`, `core/state/source_blocklist_providers.dart`, `widgets/wishlist_entry.dart`,
`features/wishlist/presentation/screens/wishlist_screen.dart`, `test/source_rules_test.dart`, `test/wishlist_test.dart`.
Changed: `catalog_worker.dart`, `catalog_providers.dart`, `utils/providers.dart`, `main.dart`, `unlock_service.dart`, `app_ads_config.dart`,
`unlock_sheet.dart`, `lock_badge.dart`, `wishlist_providers.dart`, `wishlist_button.dart`, `store_scaffold.dart`, `home_screen.dart`,
`app_details_screen.dart`, `profile_screen.dart`, `app_router.dart`, `pubspec.yaml` (6.2.0+614).

## Requests
Two small reads of `app_config` while the app runs (ads settings, only when an Orion/F-Droid app is looked at; the hidden list, once at
start and when the admin changes it). No polling.

## Honest notes
Dart was NOT compiled or run here (no Flutter SDK). Please run `flutter analyze` and `flutter test` and send me any error.
The Python side is tested (all six suites pass).

## v34.1 (6.2.1+615) - "Ads: None" on the details page
The details page showed **None** in the Ads box for every Premium member, even when the app contains ads (the box was
`hasAds && !isPremium`). Premium only removes ads inside DarkStore itself; it says nothing about the ads an app brings.
Now the box shows the app's own flag for everybody: **Contains ads** when the developer ticked it (or F-Droid lists the
"Ads" anti-feature), otherwise **None**. I checked the database: the flag is saved (12 of 65 apps have it) and copied when a
submission is approved, so no data change is needed. Only `app_extras.dart` changed (plus the version).
If an app still says None, its developer did not tick "Contains ads": open the app in the admin app (Apps) or ask the developer to
edit the app.

## v34.2 (6.2.2+616) - "NEW" tag only for apps added this week
64 of 65 apps had the stored `is_recent` flag on, so almost every app showed NEW. The flag is now combined with the age:
an app is NEW only if the flag is on AND it was added less than 7 days ago (`created_at`). The admin "Recent" switch can still
hide the tag on one app, but can no longer keep it past a week. Only `lib/data/supabase/sb.dart` changed. F-Droid/Orion apps
keep their own rule (added/updated in the recent window).
