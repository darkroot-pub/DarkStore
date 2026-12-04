# v36 (6.4.0+618) - Developer panel

The "Developer dashboard" box and the long "My apps" list on the Profile page are now one **Developer panel** screen
(`/developer-panel`) with five tabs. The Profile page keeps a compact card (Live / In review / Needs you + an
"Open developer panel" button + a "+" for a new app).

## Tabs
- **Overview** - your public developer card, a "Next step" suggestion (add your first app / an app is suspended /
  a submission needs fixing / in review / apps on hold / promote), four tappable numbers (Live apps with the average
  rating, In review, Needs you, Followers), quick actions (New app, Send a new build, Edit app details, Publishing
  guide) and the latest submissions. The numbers jump to the matching tab with the right filter.
- **My apps** - one card per app: icon, version, category, size, state (Live / Upcoming / On hold / Suspended /
  Pending), rating, "Contains ads", the hold or suspension reason, and actions: View, Edit details, New build,
  Put on hold / Publish again. Filter chips appear when they make sense.
- **Submissions** - rejected first (reviewer feedback, "Fix and send again", Security report, Delete), then in review
  (the live security check with Withdraw), then approved. Filter chips with counts.
- **Promote** - the banner auction card, plus "Make your store page stronger": a completeness bar per app (icon,
  description, 3+ screenshots, video, what's new, category) with what is missing and a shortcut to edit.
- **Help** - Publishing guide, Help and support, and short answers about the automatic check, updates, store page
  changes and "on hold".

Tabs with something to do show a red / amber count (suspended apps; rejected or in-review submissions).

## Notes
- No new network requests: the panel reads the same data the Profile page already loaded.
- Hold / publish again / withdraw / delete moved from the Profile page into `dev_app_actions.dart` (same behaviour,
  withdraw and delete now ask first).
- Open a tab directly with `/developer-panel?tab=apps|submissions|promote|help`.

Files: `lib/features/developer_panel/` (new), `profile_screen.dart`, `app_router.dart`, `test/dev_panel_logic_test.dart`.
