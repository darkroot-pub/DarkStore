# v26: full screen + "Publish your own app" guide

**Not compiled** (no Dart SDK where this was written). Run `flutter analyze` and `flutter test` first.

## Full screen
- The app now draws behind the status bar and the navigation bar, and both are see-through (`main.dart`).
  Screens already used SafeArea / MediaQuery padding, and the bottom bar sits inside a SafeArea, so content stays clear of the bars.
- Phones with a notch: the app also draws into the cut-out area (`res/values-v28`, `values-night-v28`).
- Settings > Look & feel > Screen > **Hide system bars**: true immersive full screen. A swipe from the edge shows the bars for a moment (`PerfSettings.fullScreen`).

## Publish guide
- **Home notice** (`widgets/publish_guide_notice.dart`): a small card under the announcement, "Made an app? Publish it on DarkStore.", with a button and a close (x).
  Closing it is remembered on the phone. It comes back only when the admin changes the notice text, or presses **Show notice again to everyone**, or changes `noticeId`.
- **Guide page** `/publish-guide` (`features/publish_guide`): intro, **video**, numbered steps, big "Submit my app" button into `/submit`.
  Also reachable from Settings > About > "Publish your own app", so it still exists when the notice is hidden.
- **Video**: YouTube link or a direct .mp4 / .webm link, played by the same inline player as app trailers (tap to play, nothing autoplays).
- **Admin panel > Content > Publish guide** (admin app `lib/publish_guide_tab.dart`): guide on/off, notice on/off, notice emoji/text/button, page title/intro, video link + show switch + title, button text, footer note, and the list of steps (add, edit, reorder, hide, delete). Live preview of the notice.
  Stored in `app_config` key `publishGuideConfig`. No table change is needed; with no row the app shows the built-in text and five steps.
- Optional SQL: `docs/supabase_publish_guide.sql` lets staff with the "content" permission save the row (admins can already).

## Files
User app: `data/models/publish_guide_config.dart`, `widgets/publish_guide_notice.dart`, `features/publish_guide/.../publish_guide_screen.dart`, `core/state/announce_provider.dart`, `navigation/app_router.dart`, `home_screen.dart`, `settings_screen.dart`, `core/state/perf_settings.dart`, `main.dart`, `android/.../res/values-v28`, `values-night-v28`, `test/publish_guide_test.dart`.
Admin app: `publish_guide_tab.dart` (new), `shell.dart`, `sb.dart` (config key list).
