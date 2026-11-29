# App v31 (6.1.7+611) - Banner auction

* New page **Banner auction** (Profile > Banner auction, for developers; also opened by the "You won" push):
  round countdown, your points, watch an ad (+points), bid for one of your live apps, leaderboard, "How it works" with
  the admin's own steps and demo pictures, recent winners.
* **Winner flow:** upload the banner picture (or paste a https link), headline/small text/button text with a live preview,
  send for approval, see "Waiting / needs changes / live".
* **Home banner:** an approved auction banner shows as a picture banner with a "Sponsored" tag and opens the app page.
  Banners now honour `banners.ends_at` (hidden after it, even offline).
* Auction pushes always show (they are personal, not announcements).
* Needs notifier v3.4 + `sql/02_auction.sql`. Without them the page shows "Could not load the auction" and nothing else breaks.
* Includes v28-v30 (UI, update pushes, notification test).

Not compiled (no Dart SDK here): run `flutter pub get && flutter analyze && flutter test`. New test: `test/auction_models_test.dart`.
English text only for this page.
