# Task R4: iPhone check (Norman, about 10 min)

The build from commit "feat(widgets): LIRR and Metro-North widgets and Live Activity" is
installed on Norman's iPhone (2026-11-21). The Simulator can't add or configure widgets
without taps, so these checks are on the phone. Report each one as ✅ or ❌. A screenshot
helps for #3 and #4.

1. **Auto stays on the subway by default.** With an Auto widget (home screen or lock
   screen) near Penn Station, and Settings → Auto widgets include left at the default
   (LIRR and Metro-North off), the widget shows a subway station, not LIRR Penn Station.
2. **Auto include switches it.** In Settings → Auto widgets include, turn **LIRR** on.
   The same Auto widget now shows LIRR Penn Station when LIRR is the nearest. Turn it
   back off afterward if you want the default.
3. **Station widget, Jamaica (LIRR).** Long-press a widget → Edit Widget → Show →
   search "Jamaica" and pick the LIRR station. Rows look like `RON Ronkonkoma 1:19 PM · Trk 8`
   (one train per row, clock time + track, no track when the feed has none). Small: the
   name may be cut off before the time. Lock screen circular: badge + "1:19". Rectangular:
   2 rows.
4. **Track a railroad train.** In the app, open an LIRR station (Nearby → LIRR filter, or
   Search), tap a row → **Track this**, then lock the phone. The card's big text is the
   clock time + track (`1:19 PM · Trk 8`), then "then 1:49 PM, 2:19 PM · Ronkonkoma",
   the station name and "as of". In the Dynamic Island, the compact right side is the
   clock time ("1:19").

Also worth a look while you're there: an "Auto Subway" widget with MTA Subway turned off
in Settings → Systems should say "Turn on MTA Subway in Settings".
