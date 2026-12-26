# Watch widget activity log (diagnostic) — short design

Date: 2026-12-26. Branch: `feat/apple-watch`. Size: small change.

## Why

Norman got back to NYC on 2026-12-26 at 8 AM, after the build with W14 (installed on the iPhone at
12:17 PM ET on 2026-12-25). The watch face stayed on 110 St-Malcolm X Plaza (his Home place,
"6.3 mi") while he passed other stations. With W14 in place, an old location should show the train
glyph or "Open Trackside to find nearby stations", not a station. So either the watch never got the
new build, or the watch face isn't getting fresh locations or isn't reloading. We have no evidence
either way: the watch widget logs nothing. This log gets that evidence before item 1 (watch face
follows the nearest station) is designed.

## Goals

- Every watch-face timeline load writes one line to the watch's `widget-log.json`, as the phone's
  widgets do: time, family (rectangular/circular), station, path (fetched / reused / fetchFailed /
  noStation), and where the widget thought it was (how old the fix was, accuracy, saved place).
- The watch app shows those lines, newest first, in a "Widget Activity" screen.
- The screen's header shows which build is running (short git commit), so a stale watch install is
  obvious.

## Non-goals

- Fixing item 1. That waits for the log.
- Changing what the watch face shows, its location rule (W14), or its reload timing.
- A log on the phone of the watch's activity (the watch reads its own App Group only).

## Anti-goals

- New widget-side store writes beyond `widget-log.json` (CLAUDE.md allows `appendWidgetLog`).
- Changing TracksideCore behavior. `WidgetLogEntry`, `SharedStore.appendWidgetLog` and its 50-line
  cap are used as they are.

## Approaches

1. **Reuse the phone's log (picked).** Pass the same `WidgetLoader.Log` closure the phone builds
   (`logger(family:)` pattern) from the watch provider, plus one line for the no-location path, and
   read `store.widgetLog` in a watch screen. Same format as the phone's Widget Activity, no core
   change.
2. **A new watch-only log type with more fields** (raw cached vs stored fix ages, denied status).
   More detail, but needs a core change (test-first) and a second format. Not worth it for a
   diagnostic unless approach 1's log turns out too thin.
3. **Console logging (`os_log`) only.** No UI; Norman would need Xcode attached to the watch to read
   it on a commute. Rejected.

Norman picked "build the activity log first"; approach 1 is my call.

## Design

- **Widget (`TracksideWatchWidgets/WatchWidgets.swift`):** `getTimeline` passes
  `context.family` to `load`. The load passes a logger that appends a `WidgetLogEntry` (same fields
  as the phone's `logger(family:)`) to `WatchWidgetStore.shared`. `getSnapshot` (previews) does not
  log, matching the phone only logging timelines.
- **No-location path (W14 guard):** before returning the no-location entry, append one entry with
  path `.noStation`, station nil, and a `LocationNote` for the newest fix it had (stored or cached),
  with `fromWidget: true` for the cached one, so the line reads e.g. "noStation · fix 47 min old". If
  it had no fix at all, the location is nil. Denied/restricted also logs `.noStation` with no
  location. (My call: no new `Path` case, so core stays unchanged.)
- **Watch screen:** a "Widget Activity" row at the bottom of the Places list opens a screen listing
  the entries newest first, two lines each, the same text as the phone's `WidgetActivityView.line`
  (`USFormat` for clock, seconds and distance). Empty: "No widget activity yet". Header: "Build
  <short commit>".
- **Build stamp:** a build script on the TracksideWatch target writes `git rev-parse --short HEAD`
  into the built app's Info.plist (key `TracksideCommit`); the screen reads it from `Bundle.main`.
  Shows "unknown" if missing. (My call; the builder may adjust the script's sandbox settings.)
- **Shown in Release builds too**, like the phone's Widget activity in Settings.

## Verify

- Both schemes build; `swift test` unchanged (275).
- Simulator: the watch widget can't be placed without taps, so call the provider path where possible;
  otherwise Norman checks on the device. The screen opens from Places in the Simulator with
  `-watchPage places` and a seeded `widget-log.json`, and shows the build commit.
- Install on Norman's watch from Xcode (watch destination), since the iPhone install may not have
  reached it. Norman wears it for a commute, then reads Widget Activity.

## Left to the builder

- Exact layout of the watch rows (font sizes) within the watch app's existing style.
- How the Widget Activity row is styled in the Places list.
