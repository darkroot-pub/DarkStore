# v36.1 (6.4.1+619) - Switch looked broken when ON

When a switch was ON (Notifications, Settings), the white round thumb was missing: only a tick floated on the coloured
track. Cause: the switches passed `activeColor: Pal.accentFill`. In Flutter that overrides the theme's thumb colour,
so the thumb got the same colour as the track and disappeared.

Fix: `settings_screen.dart` no longer passes `activeColor`; the app theme (white thumb on an accent track) applies, and the
tick on the thumb is drawn in the accent colour (a white tick on a white thumb would be invisible). The data-source
switches (`data_sources_picker.dart`) keep their per-source colour on the *track* (`activeTrackColor`), not the thumb.
