# Watch Widget Activity Log Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The watch face logs every timeline load to the watch's `widget-log.json`, and the watch app shows that log with the running build's commit.

**Architecture:** The log-line text moves into TracksideCore (`WidgetLogEntry.lines`, test-first) so the phone's Widget Activity and the watch's share it. The watch provider passes the same kind of logger the phone uses, plus one line on the W14 no-location path. A new watch screen under Places reads `store.widgetLog`; a build script stamps `git rev-parse --short HEAD` into the watch app's Info.plist.

**Tech Stack:** Swift 6, SwiftUI (watchOS 26 / iOS 26), WidgetKit, XcodeGen, Swift Testing (TracksideCore).

**Spec:** `docs/superpowers/specs/2026-12-26-watch-widget-activity-design.md`

## Global Constraints

- Push `feat/apple-watch`, never `master`. Commit with a pathspec only (Norman has unrelated staged files in `docs/appstore/`).
- Widget-side store writes: only `lastKnownLocation`, `autoShown` and `widget-log.json` (`appendWidgetLog`).
- Don't change TracksideCore behavior; new core API only with a failing test first.
- `USFormat` for all clock/seconds/distance text. US units, 12-hour clock.
- Never hand-edit `.xcodeproj`; run `xcodegen generate` after adding files.
- Simulators in the background only (`simctl`); no `open -a Simulator`, no synthetic clicks.
- Commit trailer: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Empty log (fresh install, widget never loaded): the screen says "No widget activity yet", not a blank list.
2. No-location reload with no fix at all (stored and cached both nil): logs a line with no location, doesn't crash.
3. Denied/restricted location: logs `.noStation` with no location (never a fix age that wasn't used).
4. Build stamp missing (script didn't run, e.g. an archive without git): header shows "Build unknown".
5. Phone Widget Activity text unchanged after the refactor (same two lines for the same entry).

---

### Task 1: Shared log-line text in core

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Store/WidgetLogEntry.swift`
- Test: `TracksideCore/Tests/TracksideCoreTests/WidgetLogTests.swift` (add to it)
- Modify: `Trackside/WidgetActivityView.swift:23-36` (use the new API; delete the private `line`)

**Interfaces:**
- Produces: `extension WidgetLogEntry { public var lines: (first: String, second: String?) }`. `first` = `[USFormat.clock(at), family, station, path.rawValue + " (USFormat.seconds(fetchSeconds))" when present]` joined by `" · "`, nils skipped. `second` = nil when `location` is nil, else `("fix " | "saved fix ") + "\(Int(age / 60)) min old"`, plus `" ±" + USFormat.distance(meters: accuracy)` when accuracy is set, then `" · " + place + " " + USFormat.distance(meters: placeMeters)` when both are set. Exactly the phone's current `WidgetActivityView.line` text, split at its `"\n"`.

- [ ] **Step 1: Write the failing tests**
  - `linesWithoutLocation`: entry (family "rectangular", station "110 St", path `.fetched`, fetchSeconds 1.2, location nil) → `first == [USFormat.clock(at), "rectangular", "110 St", "fetched (\(USFormat.seconds(1.2)))"].joined(separator: " · ")`, `second == nil`.
  - `linesNoStationStaleFix`: station nil, path `.noStation`, location `LocationNote(age: 47*60, accuracy: nil, fromWidget: false, place: "Home", placeMeters: 10140)` → `first` ends with `" · noStation"` and has no station part; `second == "saved fix 47 min old · Home " + USFormat.distance(meters: 10140)`.
  - `linesWidgetFixWithAccuracy`: `fromWidget: true`, age 90, accuracy 30, place nil → `second == "fix 1 min old ±" + USFormat.distance(meters: 30)`.
- [ ] **Step 2: Run, expect FAIL** — `cd TracksideCore && swift test --filter WidgetLog` → "value of type 'WidgetLogEntry' has no member 'lines'".
- [ ] **Step 3: Implement `lines`** in `WidgetLogEntry.swift` (move the phone's `line` logic).
- [ ] **Step 4: Run, expect PASS** — `swift test` → all pass (275 + 3).
- [ ] **Step 5: Phone uses it** — `WidgetActivityView` shows `Text([l.first, l.second].compactMap { $0 }.joined(separator: "\n"))`; delete the private `line(_:)`. Build: `xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build` → `** BUILD SUCCEEDED **`.
- [ ] **Step 6: Commit** — `git commit -m "refactor(core): WidgetLogEntry.lines for the phone and watch activity logs" -- <the three files>`.

### Task 2: Watch widget writes the log

**Files:**
- Modify: `TracksideWatchWidgets/WatchWidgetLocation.swift`
- Modify: `TracksideWatchWidgets/WatchWidgets.swift` (provider only)

**Interfaces:**
- Consumes: `WidgetLoader.load(... log: WidgetLoader.Log ...)`, `WidgetLogEntry`, `SharedStore.appendWidgetLog(_:)`.
- Produces:
  - `WatchWidgetLocation.noLocationNote(denied: Bool, stored: CodableLocation?, cached: CodableLocation?, places: [SavedPlace], now: Date) -> WidgetLogEntry.LocationNote?` — nil when denied or both fixes nil; otherwise the newer fix (cached wins only when strictly newer, as `WatchLocation.choose` does), `fromWidget: true` for cached and `false` for stored, `accuracy: nil`.
  - `WatchProvider.load(family: String) async -> (entries: [TransitEntry], reload: Date)`.

- [ ] **Step 1: Write the checks** — scratch harness outside the repo (as for W14: a Swift package in the scratchpad symlinking the real `WatchWidgetLocation.swift` and `TransitEntry.swift`, depending on TracksideCore). Assertions: denied → nil; no fixes → nil; stored 47 min old only → `age == 2820`, `fromWidget == false`; cached 1 min + stored 10 min → `fromWidget == true`, `age == 60`; equal timestamps → stored (`fromWidget == false`); `place` is the nearest saved place's name.
- [ ] **Step 2: Run, expect FAIL** (function missing).
- [ ] **Step 3: Implement `noLocationNote`.**
- [ ] **Step 4: Run, expect PASS** (all assertions).
- [ ] **Step 5: Wire the provider** — `getTimeline` calls `load(family: context.family.logName)` (add a watch `logName`: `.accessoryRectangular` → "rectangular", `.accessoryCircular` → "circular", else `String(describing:)`). `getSnapshot` calls the same load with no logging (pass a flag or a no-op logger). On the loader path pass a logger built like the phone's `WidgetLoader.logger(family:)` but writing to `WatchWidgetStore.shared`. On the no-location path append `WidgetLogEntry(at: now, family:, station: nil, path: .noStation, snapshotAge: nil, fetchSeconds: nil, location: noLocationNote(...))` before returning.
- [ ] **Step 6: Build** — `xcodegen generate && xcodebuild -scheme TracksideWatch -destination 'platform=watchOS Simulator,id=41BF9E64-B014-4C0F-B38D-D33FA76FB54A' build` → `** BUILD SUCCEEDED **`.
- [ ] **Step 7: Commit** — `git commit -m "feat(watch): watch face logs each reload to widget activity" -- <the two files>`.

### Task 3: Watch Widget Activity screen and build stamp

**Files:**
- Create: `TracksideWatch/WidgetActivityScreen.swift`
- Modify: `TracksideWatch/PlacesView.swift` (row at the bottom of the list, and in the empty state)
- Modify: `project.yml` (TracksideWatch: build script)
- Create: `docs/build-logs/watch-widget-activity.txt`, `docs/screenshots/watch-widget-activity.png`

**Interfaces:**
- Consumes: `WidgetLogEntry.lines` (Task 1), `SharedStore.widgetLog`, `WatchStore.shared`.
- Produces: `struct WidgetActivityScreen: View` (no parameters).

- [ ] **Step 1: Build stamp** — in `project.yml` under TracksideWatch add a `postBuildScripts` entry "Stamp commit", `basedOnDependencyAnalysis: false`, running `plutil -replace TracksideCommit -string "$(git -C "$SRCROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)" "$TARGET_BUILD_DIR/$INFOPLIST_PATH"`; set `ENABLE_USER_SCRIPT_SANDBOXING: NO` for that target if the script is blocked. Verify after a build: `plutil -extract TracksideCommit raw <built TracksideWatch.app>/Info.plist` prints the HEAD short hash.
- [ ] **Step 2: Screen** — `WidgetActivityScreen`: title "Widget Activity"; first row "Build " + `Bundle.main.object(forInfoDictionaryKey: "TracksideCommit") as? String ?? "unknown"` (secondary style); then `store.widgetLog.reversed()`, each row `first` in `.footnote` and `second` below in `.caption2` secondary, monospaced digits; empty → "No widget activity yet". Re-read the log on appear.
- [ ] **Step 3: Places link** — a `NavigationLink("Widget Activity")` at the bottom of the Places list and below the empty-state text. Use a destination that doesn't collide with `navigationDestination(for: UUID.self)` (e.g. a separate `Hashable` value or a view-destination link). Add a DEBUG hook `-openWidgetActivity 1` (like `-openPlace`) for the screenshot.
- [ ] **Step 4: Builds** — `xcodegen generate`; TracksideWatch (watch Simulator) and Trackside (iPhone 17 Simulator) → `** BUILD SUCCEEDED **`; `cd TracksideCore && swift test` → all pass.
- [ ] **Step 5: Simulator check** — boot the paired watch Simulator; seed the watch App Group `widget-log.json` with three entries (fetched with a widget fix, reused, noStation with a 47-min saved fix) by writing the JSON `SharedStore` reads; launch with `-watchPage places -openWidgetActivity 1`; screenshot → `docs/screenshots/watch-widget-activity.png` (`sips -Z 1200`). Expected: build hash header, three rows newest first, text matching Task 1's format. Also launch with an empty log → "No widget activity yet".
- [ ] **Step 6: Device install** — try `xcodebuild -scheme TracksideWatch -destination 'platform=watchOS,id=B0BC3D87-F7C5-5B6B-BE89-8C9AE75497F4' -allowProvisioningUpdates DEVELOPMENT_TEAM=DZRPJF9JB6 CODE_SIGN_STYLE=Automatic build`, then `xcrun devicectl device install app --device B0BC3D87-F7C5-5B6B-BE89-8C9AE75497F4 <built .app>`. Also build/install the iPhone app as in CLAUDE.md. If the watch refuses, record the exact error and write Norman's steps (Xcode → TracksideWatch scheme → his watch → Run).
- [ ] **Step 7: Build log** — `docs/build-logs/watch-widget-activity.txt`: last 15 lines of xcodegen, each xcodebuild, devicectl install, swift test; the Task 2 harness results; the Simulator check.
- [ ] **Step 8: Commit and push** — `git commit -m "feat(watch): Widget Activity screen with build stamp" -- <files>`; `git push origin feat/apple-watch`.
