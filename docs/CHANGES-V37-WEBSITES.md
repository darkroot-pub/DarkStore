# v37 (6.5.0+621) - Websites tab, Chat moved to Profile, download counts

## Websites (new tab, replaces Chat in the bottom bar)
- Anyone signed in can share a website (link only, https only). It goes live at once; the admin can suspend it at any time.
- Explore: search, category chips (Portfolio, Tools, Games, Blog, Business, Education, Other), Popular / New order, pull to refresh.
- Website page: picture, host, description, who shared it, likes / views, Preview here, Open in browser, Like, Share, Report.
- Preview: full-screen WebView, locked down - no JavaScript bridge to the app, https links only (http:, intent:, market: blocked),
  the address bar always shows the host that is really on screen, cookies and storage are cleared when it closes.
- My websites (Profile): numbers, status, the reason when suspended, edit, delete. Limit per person is set by the admin (default 5).
- Reports: after 5 reports from different people a website is hidden until an admin looks at it (number is an admin setting).

## Chat moved to Profile
- Profile has a new "Messages" row with the unread badge. Chat is a normal page (back button) instead of a tab.
- The unread badge now shows on the Profile tab.
- The bottom bar tab 4 is "Sites" (translated in all 7 languages).

## Download counts
- Counted when a download finishes: once per person per app (re-downloads and updates do not add).
- Shown on the app page as "1.2K downloads" when the number is above 0.
- Two switches: one for the whole store (admin -> Websites -> "Show download counts on app pages") and one per app
  (admin -> Apps -> Edit -> "Show download count on the app page"). Counting continues while hidden.
- F-Droid and Orion apps are not counted (they are not in the DarkStore database).

## Database (already applied to the project)
sites, site_likes, site_reports, app_download_events; apps.download_count and apps.show_downloads (also in apps_public);
functions admin_site_action, record_app_download, site_view, site_open; config rows siteConfig and downloadsConfig;
staff area "sites" (moderator and content may change, viewer may read).
Tested inside a rolled-back transaction: owner cannot change status or counters, 5 reports auto-hide, admin suspend / restore,
downloads count once per person.

## Not compiled
The Dart code could not be compiled in this environment. Run `flutter analyze` and `flutter test` before releasing.
