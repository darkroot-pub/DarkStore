# v35 (6.3.0+617) - Faster auction page, real loading progress

## Why it was slow
The server opened a new secure connection for every database call and ran about five of them one after another
(wallet, your apps, your banners, ads today, ads this round) before it could answer. The app showed only grey boxes
until all of it was done.

## Server (notifier 3.6.1)
- `supa.py`: one keep-alive HTTPS session per thread, so only the first call pays for the connection.
- `auction.py` `/auction/state`: the independent reads now run at the same time (about the time of the slowest one,
  not the sum). The answer also carries `tookMs`, how long the server needed, for checking in the logs.

## App
- **Opens at once**: the last good answer is saved on the phone (per account, up to 12 h). The page shows it
  immediately with a thin line on top and "Showing the page saved 2 min ago. Updating now...", then swaps in the fresh
  answer. The countdown of the saved copy is already shortened by its age.
- **Real percentage** when there is nothing saved yet (first visit): 0 % start, 15 % server address ready, 30 % sign-in
  checked, 85 % the server answered, 100 % page ready. The steps are ticked as they really finish. The wait for the
  server cannot be measured while it runs, so the bar stays at 30 % until the answer arrives; the seconds counter and
  the spinner show it is alive.
- **Slow connection**: after 8 s a note says it is slower than usual; after 16 s a "Try again" button appears.
- **Tips** about the rules rotate every 4 s while waiting.
- **Offline**: if the update fails and a saved copy exists, the page stays usable with "Could not update. Showing the
  page saved ..."; raw network error text is never shown.

Files: `auction_progress.dart` (new: steps + saved copy), `auction_loading.dart` (new), `auction_screen.dart`,
`auction_service.dart`, `auction_models.dart`, `notifier_api.dart` (`onStage`), `test/auction_progress_test.dart`.
