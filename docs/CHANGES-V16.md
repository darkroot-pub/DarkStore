# v16 – suggestions, limits, chat rules, Home layout, share text (store app)

## Suggestions (all computed on the phone, tuned from the admin panel -> Suggestions)
- **Suggested for you** (Home): a taste profile is built on the phone from the apps the person has installed, saved
  and opened (categories, developers, words in names/descriptions). Every public DarkStore app is scored on that taste
  plus rating, featured, popular and how new it is. New people with no history see the best/newest/featured apps.
- **Because you looked at / saved / use X** (Home): apps similar to one the person touched.
- **Similar apps** (app page): same category / developer / wording as the app being viewed.
- **New & rising** (Home): recent + popular + well-rated apps, the same for everybody.
- Rules: pinned apps first, blocked apps never, installed (and saved) apps hidden, a small daily shuffle that is stable
  for one person for one day, and a cap per category so a row stays varied. A suggestion error never breaks Home.
- Nothing about the person's taste is sent to the server. The "opened pages" list stays on the phone (30 apps max).
- Code: `core/recommend/recommender.dart` (pure Dart), `view_history.dart`, `core/state/recommend_provider.dart`,
  `widgets/suggestion_shelf.dart`, `data/models/recommend_config.dart`; test: `test/recommender_test.dart`.

## Limits and chat rules (enforced by the database, admin panel -> Rules)
- Submission limits (pending at once / per 24 h) now come from `app_config.limitsConfig` (default 3 / 5, 0 = no limit).
- Chat rules from `app_config.chatRules`: longest message, slow mode, block links, banned words (admins are exempt;
  unreadable settings let messages through). The chat box stops typing at the maximum length; the database message
  ("Slow mode is on. Please wait 12 seconds…") is shown as written.

## Home layout (admin panel -> Home layout)
- Show/hide Collections, Saved, New arrivals, Recommended, Popular, Coming soon, Recent; custom shelf titles.

## Share text (admin panel -> Share text)
- The message sent from an app page and from the invite screen is editable with {app} {developer} {category}
  {code} {link}; the link is always included.

New config rows (already created in the database): `limitsConfig`, `chatRules`, `recommendConfig`, `homeLayout`, `shareConfig`.
Changed: home_screen, app_details_screen, referral_screen, chat_thread, announce_provider, translations (+14 keys, EN/NE/HI).
Not compiled here (no Flutter SDK): run `flutter analyze` and `flutter test test/recommender_test.dart`.
