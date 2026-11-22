# Widget refresh: diagnostics and fix (one Mac session)

Norman's report (2026-11-21): on his iPhone the widgets update only when he
taps ↻.

## What the code shows (controller, read from master 390fcf5)

1. `TransitProvider.timeline` returns 11 entries, one per minute for 10
   minutes after the fetch, then asks for a reload at `fetchedAt + 10 min`.
   `.after(date)` only means "no sooner than". iOS gives each widget roughly
   40–70 background reloads a day, and a 10-minute cadence would need 144.
   So iOS spaces reloads out, often 15–60+ minutes apart. In between, the
   widget sits on its last entry, which reads `--` once it's 10 minutes old.
2. `AppModel.refresh` (used by every app refresh, including the 45 s loop)
   saves fresh snapshots to the App Group but never calls
   `WidgetCenter.shared.reloadAllTimelines()`. Opening the app doesn't update
   the widgets. Reloads requested while the app is in the foreground don't
   count against the widget's daily budget, so this is free.
3. Not known yet: whether background reloads that do happen sometimes fail to
   fetch. The widget extension has a short time budget and its fetch result
   is never recorded.

## Changes

1. **Reload widgets after an app refresh.** At the end of `AppModel.refresh`,
   call `WidgetCenter.shared.reloadAllTimelines()`, at most once every 60 s
   so the 45 s loop doesn't spam it.
2. **Widget diagnostics log.** Add `SharedStore.appendWidgetLog(_:)` and
   `widgetLog` in TracksideCore, writing `widget-log.json` in the App Group.
   Keep the last 50 entries, each
   `{ at: Date, family: String, station: String?, path: "reused" | "fetched" | "fetchFailed" | "noStation", snapshotAge: seconds, fetchSeconds: Double? }`.
   Write a failing test first: round trip, cap at 50, a corrupt file reads as
   `[]`.
   - In `TransitProvider.timeline`, append one entry per call.
   - In the app, under Settings → About, add **Widget activity**: a list of
     the entries, newest first, as "3:42 PM · medium · 110 St · fetched (1.2 s)".
3. **Verify:** run `swift test`, the Simulator build, and a device build and
   install. Write the last 15 lines of each to
   `docs/build-logs/widget-refresh.txt`. Commit
   `fix(widgets): reload after app refresh; widget activity log`, then push
   `master`.

## Then Norman (no taps needed, about 3 hours)

Leave the widgets on the home and lock screen and use the phone normally,
without tapping ↻ and without opening Trackside. Then open Settings → Widget
activity and send a screenshot. The gaps between entries show how often iOS
really reloads, and any `fetchFailed` lines show broken background fetches.

## Also check: station name wrapping (fix already on master)

`Trackside/StationCardView.swift` header: subway names no longer get
squeezed to one letter per line next to many route badges. The badges now
wrap under the name when they don't fit. After the build, run the Simulator
in the background with `xcrun simctl location set <UDID> 40.7359,-73.9906`
(Union Sq) and launch the app. Save a screenshot, downscaled
(`sips -Z 1000`), to `docs/screenshots/header-wrap.png`. "14 St-Union Sq" must
read on one or two normal lines with the 4 5 6 L N Q R W badges below it.
Include the screenshot in the same commit.
