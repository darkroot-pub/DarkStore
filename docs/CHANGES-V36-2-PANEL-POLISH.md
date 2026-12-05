# v36.2 (6.4.2+620) - Cleaner banner-auction card, calmer developer panel, lower nav bar

## Banner-auction card (Profile and Developer panel)
Neutral surface with one gold accent instead of the orange-bordered gradient. Small gold icon, "BANNER AUCTION" label,
the title, one Hinglish line, the three steps as plain numbered words (no boxes) and a 44 dp button. The whole card
opens the auction.

## Developer panel
- Text one notch smaller everywhere in the panel (`panel_text.dart`: headline 19, title 16, subtitle 14, body 13,
  small 12, label 12.5, caption 11).
- Header: smaller title, compact "New app" button (38 dp).
- Tabs: 36 dp chips; the count is a small badge (white on the selected tab, red/amber on the others) instead of the big
  red block that touched the chip edge.
- Filter chips: compact, no tick mark, selected = filled accent.
- App cards: 48 dp icon; ONE action row - View, Edit, New build - and a "..." menu for Put on hold / Publish again
  (before, the actions wrapped onto two lines).

## Bottom navigation bar
Default height 64 -> 58 dp, icon pill padding 4 -> 3, label 11.5 -> 11 sp, floating bottom gap 10 -> 8 dp.
(Applies to the built-in bar; a festival design from the admin app still uses its own height.)
