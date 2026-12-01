# v33 - Banner auction: clearer page + "Promote your app on DarkStore" card

## What changed for the person using the app

**Developer profile and Profile tab.** A big gold card "Promote your app on DarkStore" now sits between the
profile card and the "Developer dashboard" box, where a developer sees it straight away. The text is Hinglish:
"Ads dekho, points kamao aur bid lagakar jeeto Home page ka top banner", three steps (Ads dekho > Points kamao >
Bid lagao) and the button "Abhi shuru karo". The whole card is tappable and opens the auction. The old small
"Banner auction" row in the account list was removed (the card replaces it). The card is hidden while the admin
has the auction switched OFF.

**Auction page, top to bottom:**
1. Your banner (if you won): status, deadline, picture upload with a big preview, rejection reason from the admin.
2. Status card: countdown, one sentence on where you stand and the one thing to do next (watch ads / bid / you
   are winning / you were outbid). Its button scrolls to the bid box.
3. Earn points: progress bar to unlock bidding, one watch button, the result of the last ad, the daily counter.
4. Bid: current bid, app picker, amount with live errors, one-tap amounts ("Minimum", "Take the lead",
   "Stay ahead", "All my points"), a confirm dialog that says you can raise but never lower a bid and that points
   are taken only if you win.
5. Leaderboard: winning places in gold, a "Winning line" divider, and your own row pinned when you are outside
   the top 10.
6. Recent winners.
7. How it works: open for newcomers, folded for regulars.

The note the admin writes for winners (`winnerNote`) is now shown; the old page never displayed it.

## Under the hood
- `data/auction_logic.dart` (new): pure rules (phase, lowest bid, bid needed to lead, bid problems, quick amounts,
  deadlines) that mirror `auction.py`. The server stays the judge.
- `widgets/`: `auction_hero`, `auction_bid`, `auction_board`, `auction_about`, `auction_promo_card` (new);
  `auction_parts`, `auction_banner_card` (rewritten); `auction_screen` (rewritten).
- `data/auction_open_provider.dart` (new): one small read of `app_config.auctionConfig` per app session, to hide the
  promo card when the auction is OFF. No polling.
- The auction page refreshes only on pull-to-refresh, when the countdown reaches zero, and when the app comes back
  after more than 30 seconds in the background. No timers that call the server.
- `test/auction_logic_test.dart` (new). `test/auction_models_test.dart` is unchanged and still works.
- `pubspec.yaml`: 6.1.9+613.

## Honest notes
- **This Dart code was never compiled or run here** (no Flutter SDK in the build environment). The bid-to-lead
  rule was checked against the server's ranking with a Python port; the Dart itself was not. Please run
  `flutter analyze` and `flutter test` before releasing and send me any error.
- No database change, no new SQL, no notifier change.
