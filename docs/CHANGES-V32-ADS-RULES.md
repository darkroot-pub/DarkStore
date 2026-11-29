# App v32 (6.1.8+612) - ask for an ad again after an update / after an admin reset
* An unlock now counts only while it is still valid: no admin reset after it, and (if the admin switched "Ask again after updates" ON for that
  app) the app has not got a newer version. The unlock sheet then says why ("A new version of X is out. Watch one ad to unlock it again" /
  "Please watch one ad again"). Changes made by the admin show live, no restart needed.
* Fixed texts: the button said "Unlock 3 Apps" even when one ad unlocks one app; "stay unlocked for good" is no longer promised.
* The rule is one function, `unlockWhy` in `lib/core/services/unlock_service.dart`; the same rule runs on the server (`ads_rewards.unlock_valid`).
  `userUnlocksProvider` is now derived (rows + app settings + app versions); `userUnlockRowsProvider` holds the raw rows.
* Needs notifier v3.5 + `sql/03_ads_unlock_rules.sql` to ask again; without them nothing changes (missing columns = rules off).
* Not compiled (no Dart SDK here): `flutter pub get && flutter analyze && flutter test`. New test: `test/unlock_rules_test.dart`.
