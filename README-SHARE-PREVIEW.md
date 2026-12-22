# Share-link preview with the app's icon

When someone shares `https://darkrootstore.vercel.app/app.html?id=<app>` in Telegram / WhatsApp / Facebook, the chat now shows
**the app's icon, name, developer, category and rating** (before: the same DarkRoot logo and "Someone shared an app with you" for every app).

## Why it was generic
Chat apps read the page's `<meta property="og:...">` tags and do **not** run JavaScript. The old `app.html` had one fixed set of tags and
filled the app's details in with JavaScript afterwards, which only a person's browser sees.

## What changed (all in this folder)
| File | Change |
|---|---|
| `api/app.js` (new) | Vercel function. For `/app.html?id=…` it reads the app from Supabase (`apps_public`, public read) and returns the page with that app's tags. Hidden apps (suspended, on hold, not approved), unknown or malformed ids get the old generic card. |
| `vercel.json` (new) | Sends `/app.html` to the function. The link format does not change, so every link already shared keeps working. |
| `app-page.html` | The old `app.html`, renamed (it must be renamed: a real `app.html` file would win over the rewrite and the preview would silently stay generic). The page now uses the app data the function hands it and only falls back to the old Firebase lookup. |
| `test_app.js` | Offline test: `node test_app.js` (no network needed). |

## Deploy (3 steps)
1. In your Vercel project replace the website files with this folder's: add `api/`, `vercel.json`, `app-page.html` and **delete the old `app.html`** (Git push, CLI `vercel --prod`, or upload, whichever you use).
2. Check: open `https://darkrootstore.vercel.app/app.html?id=app_1795955100411_606`, "view page source": `og:image` must be the ForgeAPK icon. The page itself looks the same as before.
3. Telegram remembers old previews: send the link to **@WebpageBot** to refresh it (new links show the new preview straight away). WhatsApp has the same caching; a changed link or a day later fixes it.

Nothing to configure: the function uses your project's public Supabase address and the public (publishable) key, the same one inside the Android app.
To override, set `SUPABASE_URL` / `SUPABASE_ANON_KEY` in Vercel > Settings > Environment Variables.

## Good to know
* The icon file must be publicly fetchable (your icons are on i.ibb.co, fine). If an app has no https icon the DarkRoot logo is used.
* How big the picture looks depends on the chat app and the icon's size (square icons often show as a smaller thumbnail beside the text).
* Changes (new icon / name) show in previews within about 10 minutes (edge cache), plus whatever the chat app itself caches.
* The function sends only public fields (no APK link). It makes one Supabase request per uncached link open (about 6 per hour per shared app at most because of the cache).
* Not part of this change: the website's home list (`index.html`) still reads the old Firebase database for the app list. If it looks stale or empty, say so and I will move it to Supabase too.
* Tested offline with your real ForgeAPK data and hostile text; **not tested on a live Vercel deploy** (this workspace cannot reach the internet).
