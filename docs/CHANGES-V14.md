# v14 – push update build (store app)

Reads what the new admin tabs write (all live, no new build needed for changes):
- **Guard**: `register_device` now honours the database settings. Accounts an admin unsuspended are never
  auto-suspended again; optional "warnings first": the app shows an "Account warning" dialog
  (`GuardWarningHost`) with the warnings left before suspension.
- **Announce**: strip at the top of Home (`AnnounceStrip`), schedule/audience/link/dismiss aware.
- **Features**: Submit apps, Chat and Reviews can be switched off (`FeatureOffView` / snackbar).
- **Push update**: release notes in the update dialog, minimum version (cannot skip), "ask again after N hours".

New: `data/models/announce_config.dart`, `feature_flags.dart`, `core/state/announce_provider.dart`,
`widgets/announce_strip.dart`, `feature_off_view.dart`, `guard_warning_host.dart`.
Changed: `main.dart`, `device_guard_service.dart`, `update_*`, `update_dialog.dart`, Home/Chat/Submit/App-details screens, translations (+5 keys).
SQL (already applied to your project): `docs/supabase_guard_settings.sql`.
Not compiled here (no Flutter SDK).
