# CLAUDE.md

Guidance for Claude Code working in this repository.

## What this is

**Trackside** is an iPhone app with home screen widgets, lock screen widgets
and a Live Activity. (Its old working name, NYC Transit, stays in the repo,
target, scheme and bundle IDs.) It shows live NYC Subway and PATH arrival times for a
saved place or the nearest station (GPS). It is a personal app first, built so
it can go to the App Store later. It has no server: the phone reads the public
MTA and PATH feeds directly, and no API key is needed.

- **Design (binding):** `docs/superpowers/specs/2026-11-19-nyc-transit-widget-design.md`
- **Plan (task by task):** `docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md`
- **Rulings (binding; they override the plan text where they differ):** `docs/superpowers/rulings.md`
- **Mockups:** `docs/mockups/v1-widgets.html` and `docs/mockups/large-widget.html` (each with a `.png` next to it; the large one's Inline widget was skipped)
- **Apple Watch (branch `feat/apple-watch`):** spec `docs/superpowers/specs/2026-12-20-apple-watch-design.md`, plan `docs/superpowers/plans/2026-12-20-apple-watch.md`, rulings `docs/superpowers/rulings-watch.md`, mockups `docs/mockups/watch-v2.png`. Core types for the watch live in `TracksideCore/Sources/TracksideCore/Watch/` plus `Store/WatchSyncPayload.swift` (Tasks 1–4, done). Watch tasks push `feat/apple-watch`, not `master`.

## Layout

- `TracksideCore/` is a local Swift package with all the logic: feeds, station
  catalog, board rows, freshness, saved places, settings and US formatting.
  **Done and reviewed (Tasks 1–8b; 234 tests).** Do not change its behavior
  without a failing test first. Read its public API before writing UI code:
  `grep -rn "public " TracksideCore/Sources --include=*.swift --exclude=gtfs-realtime.pb.swift`
- `project.yml` (XcodeGen) generates the Xcode project. Never hand-edit
  `.xcodeproj`, and keep it gitignored.
- `Trackside/` holds the app target, `TracksideWidgets/` the widget extension
  (widgets plus Live Activity), and `Shared/` the files compiled into both.
- `scripts/build_stations.py` regenerates the subway station JSON from MTA data.

## Commands

```bash
cd TracksideCore && swift test                       # core tests (also run on the Pi)
xcodegen generate                                  # after adding/removing files
xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build
xcodebuild -scheme Trackside -destination 'platform=iOS,id=<UDID>' -allowProvisioningUpdates DEVELOPMENT_TEAM=DZRPJF9JB6 CODE_SIGN_STYLE=Automatic build
xcrun devicectl list devices                       # find the iPhone UDID
xcrun devicectl device install app --device <UDID> <built>.app   # retry once if "connection interrupted"
```

## Rules

- iOS 26 target, iPhone only, bundle `com.normanhoang.trackside`, widgets
  `com.normanhoang.trackside.widgets`, App Group
  `group.com.normanhoang.trackside`, team `DZRPJF9JB6`. These match Norman's
  other app at `nyc_gay_bars_phone_app_xcode`, so copy its `project.yml`
  patterns.
- Location permission is When In Use plus `NSWidgetWantsLocation` only. Never
  ask for Always, and never add a background location mode.
- US units: ft/mi and a 12-hour clock. Use `USFormat` from TracksideCore and
  never format distances or times by hand.
- One task per session. Finish it, verify it in the Simulator as the task's
  "Mac verify" step says, save the last 15 lines of each verify command
  (xcodegen, xcodebuild, swift test) to `docs/build-logs/taskN.txt`, commit
  with the task's message, push `master`, then stop.
- Run the Simulator in the background so it doesn't take over Norman's Mac.
  Boot it with `xcrun simctl boot <UDID>` and drive it with `simctl`
  (`install`, `launch`, `location set`, `ui appearance`,
  `io <UDID> screenshot`). Don't `open -a Simulator`, activate its window, or
  use synthetic clicks (cliclick, osascript keystrokes). Some steps can't be
  done without taps, like adding or configuring widgets in Edit mode. Ask
  Norman first, or leave those steps to him with exact instructions.
- Known gaps the UI must cover (deferred from the core reviews):
  - The place editor must keep at least one route checked. If every route is
    hidden, `allowedRoutes` comes back empty.
  - The "Favorites first within" slider must stay between 200 ft and 1 mi. The
    core only clamps that value when it decodes it.
  - A failed alerts fetch saves `alerts: []`.
  - `SharedStore` locking is per process, so the app and the widget can both
    write and lose an update. Keep widget-side writes to `lastKnownLocation`,
    `autoShown` (`auto-shown.json`, plain Auto only) and `widget-log.json`
    (`appendWidgetLog`) only. The app only reads that
    log.
