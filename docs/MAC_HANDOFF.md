# Mac handoff: Tasks 9–13

You run Claude Code on the Mac, one task per session. After each push, Hermes
on the Pi pulls the branch, reviews the diff against the plan, and sends back
any fixes.

## One-time setup (~5 min)

```bash
brew install xcodegen                      # skip if `xcodegen --version` works
cd ~/repos 2>/dev/null || mkdir -p ~/repos && cd ~/repos
git clone https://github.com/normanhoang/trackside.git
cd trackside
cd TracksideCore && swift test && cd ..      # expect: 102 tests passed
```

## Build evidence (every task)

The Pi can't run Xcode, so each task commits its proof:
`docs/build-logs/taskN.txt` holds the last 15 lines of each verify command
(xcodegen, xcodebuild, swift test), so Hermes can check it from the Pi.

## Each task

1. Open a fresh `claude` session in `~/repos/trackside`.
2. Paste the prompt for that task, shown below.
3. When it says it pushed, message Hermes: **"task N pushed"**.
4. Wait for the review. If Hermes sends fixes, paste them into the same Claude
   session.

### Task 9 — Xcode project

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 9 in docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md. Implement Task 9 exactly. Run its Mac verify step (xcodegen generate, Simulator build, and swift test in TracksideCore) and paste the last lines of each output in your reply. Commit "feat(ios): xcodegen project, app + widget targets" and git push origin master. Do not start Task 10.
```

### Task 10 — App screens + Settings

```
Read CLAUDE.md, docs/superpowers/rulings.md, the Settings section of docs/superpowers/specs/2026-11-19-nyc-transit-widget-design.md, and Task 10 in the plan. Implement Task 10, including the Settings screen bullet. Use TracksideCore's public API; do not reimplement logic it already has. Run Task 10's Mac verify steps in the Simulator (custom location 40.7995, -73.9516) and take one Simulator screenshot each of Nearby, Saved, and Settings into docs/screenshots/task10-*.png. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task10.txt. Commit "feat(ios): app screens and settings", push origin master. Do not start Task 11.
```

### Task 11 — Widgets

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 11 in the plan, including the "Settings in widgets" bullet. Implement it. Run Task 11's Mac verify steps (each widget family in the Simulator, plus advancing the clock 3 min and 11 min) and save Simulator screenshots into docs/screenshots/task11-*.png. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task11.txt. Commit "feat(widgets): home + lock screen widgets", push origin master. Do not start Task 12.
```

### Task 12 — Live Activity

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 12 in the plan. Implement it. Build and install on the iPhone (see CLAUDE.md Commands). Leave the device verify step to Norman, but list exactly what he should check. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task12.txt. Commit "feat(widgets): live activity", push origin master.
```

### Rail R3 — LIRR/Metro-North in the app

```
git pull, then read CLAUDE.md, docs/superpowers/rulings.md (through R17), docs/superpowers/specs/2026-11-21-railroads-design.md, and Task R3 in docs/superpowers/plans/2026-11-21-railroads.md. Implement Task R3 exactly. Run its Mac verify steps (Simulator in the background per CLAUDE.md), save the screenshots it names to docs/screenshots/rail3-*.png downscaled to at most 1000 px tall (sips -Z 1000), and write the last 15 lines of xcodegen, xcodebuild and swift test to docs/build-logs/rail3.txt. Commit "feat(ios): LIRR and Metro-North in the app" and push origin master. Do not start R4.
```

### Rail R4 — railroad widgets + Live Activity

```
git pull, then read CLAUDE.md, docs/superpowers/rulings.md, and Task R4 in docs/superpowers/plans/2026-11-21-railroads.md. Implement Task R4 exactly. Run its Mac verify steps, including the device build and install. Write the on-device checklist from the task into docs/reviews/railR4-device-check.md, save the logs to docs/build-logs/rail4.txt and any screenshots (downscaled, sips -Z 1000) to docs/screenshots/rail4-*.png. Commit "feat(widgets): LIRR and Metro-North widgets and Live Activity" and push origin master.
```

### Task 13 — README + device install

```
git pull, then read CLAUDE.md and Task 13 in docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md (the 2026-11-19 plan). Write README.md as described, and also cover: the four systems (Subway, PATH, LIRR, Metro-North) and the Systems / Auto widgets include settings, where the docs live (spec, railroads spec, plans, rulings, MAC_HANDOFF), and that docs/superpowers/ holds the design history. Keep it under 150 lines and US units. Do a fresh device build, install and launch on the iPhone. Write the last 15 lines of xcodegen, xcodebuild (device), devicectl install and swift test to docs/build-logs/task13.txt. Commit "docs: README" and push origin master.
```

## What Norman checks on the iPhone after Task 12/13

- Home widget pinned downtown at 110 St: are the next 2/3 times within 1 min
  of the platform countdown clock?
- Track a train: does the lock screen card count down every second, show `--`
  after 11 min locked, and disappear after the train time?

---

# Apple Watch: Tasks 5–8

Branch `feat/apple-watch`. Spec: `docs/superpowers/specs/2026-12-20-apple-watch-design.md`.
Plan: `docs/superpowers/plans/2026-12-20-apple-watch.md` (Tasks 1–4 are core, done on the Pi).
Rulings for this plan: `docs/superpowers/rulings-watch.md`.

One-time, before Task 5:

```bash
cd ~/repos/trackside && git fetch && git checkout feat/apple-watch && git pull
cd TracksideCore && swift test && cd ..      # expect every test to pass
```

Same loop as above: fresh `claude` session per task, paste the prompt, then
message Hermes **"watch task N pushed"**. Always `git pull` and copy the prompt
from this file, not from an old chat message.

### Watch Task 5 — targets + phone→watch sync

```
git pull, then read CLAUDE.md, docs/superpowers/specs/2026-12-20-apple-watch-design.md, docs/superpowers/rulings-watch.md, the plan's Global Constraints, and Task 5 in docs/superpowers/plans/2026-12-20-apple-watch.md. Implement Task 5 exactly; use TracksideCore's WatchSyncPayload and SharedStore.applySync, do not reimplement them. Run the Mac verify steps with the Simulators in the background (simctl, never bring the window forward). Save screenshots downscaled (sips -Z 1200) to docs/screenshots/watch-task5-*.png and the last 15 lines of xcodegen, both xcodebuild runs and swift test to docs/build-logs/watch-task5.txt. If a step needs a tap you can't do with simctl, write the exact steps for Norman in the build log instead. Commit "feat(watch): watch app target and phone→watch sync", git push origin feat/apple-watch. Do not start Task 6.
```

### Watch Task 6 — List ⇄ Big

```
git pull, then read CLAUDE.md, the watch spec (List, Big and "Which station" sections), docs/superpowers/rulings-watch.md, the plan's Global Constraints and Review Focus, and Task 6 in docs/superpowers/plans/2026-12-20-apple-watch.md. Implement Task 6 exactly, using TracksideCore's WatchLocation, BigViewOrder (always pass BigViewOrder.selectable(rows)), WatchState, WatchFormat and USFormat. Run the Mac verify steps (Simulators in the background). Save docs/screenshots/watch-task6-list.png, -big.png, -no-location.png (sips -Z 1200) and the last 15 lines of xcodegen, xcodebuild and swift test to docs/build-logs/watch-task6.txt. Commit "feat(watch): List and Big views", git push origin feat/apple-watch. Do not start Task 7.
```

### Watch Task 7 — Places page

```
git pull, then read CLAUDE.md, the watch spec (Places section), docs/superpowers/rulings-watch.md, and Task 7 in docs/superpowers/plans/2026-12-20-apple-watch.md. Implement Task 7 exactly. Run the Mac verify steps with 3 saved places synced. Save docs/screenshots/watch-task7-places.png and -place-open.png (sips -Z 1200) and the last 15 lines of xcodegen, xcodebuild and swift test to docs/build-logs/watch-task7.txt. Commit "feat(watch): saved places page", git push origin feat/apple-watch. Do not start Task 8.
```

### Watch Task 8 — watch-face widgets + device checklist

```
git pull, then read CLAUDE.md, the watch spec (Watch face section), docs/superpowers/rulings-watch.md, and Task 8 in docs/superpowers/plans/2026-12-20-apple-watch.md. Implement Task 8 exactly. Moving TransitProvider.load into Shared/WidgetLoader.swift must not change the iPhone widgets' behavior. Build both the iPhone and watch schemes, then do a device build + install on the iPhone (watch app installs with it; see CLAUDE.md Commands). Save docs/screenshots/watch-task8-stack.png (sips -Z 1200), write docs/reviews/watch-device-check.md from the task's checklist, and the last 15 lines of xcodegen, both xcodebuild runs, devicectl install and swift test to docs/build-logs/watch-task8.txt. Commit "feat(watch): Smart Stack widget and complication", git push origin feat/apple-watch.
```

### Watch Task 6 — fix round 1

```
git pull, then read docs/superpowers/rulings-watch.md (W7–W10 are new) and Task 6 in docs/superpowers/plans/2026-12-20-apple-watch.md. Fix the watch's List/Big code (TracksideWatch/) as follows, nothing else:
1. W7: Big's selection resets when the resolved station.id changes (store the station ID with the selection, or .onChange(of: station.id) clears it), so Big opens on the new station's remembered direction.
2. W8: List line = distance + " · N min walk" via MapKit walking ETA cached per station for 5 min on the main actor (copy the phone's AppModel.walkingETA pattern); distance only until an ETA exists.
3. W9: denied permission always shows the "allow Location" sentence, even with a fresh stored fix.
4. W10: "No trains" only when freshness.canClaimNoTrains; Big shows the vacation note like List.
5. One fetch per refresh cycle: don't reload twice when location.live changes right after the loop's reload (e.g. skip the reload when live turns nil, or let the loop's reload wait for the fix).
6. Read store.watchState once per station change, not on every body redraw.
7. Don't build a new BoardModel on every StationScreen init (lazy optional @State or build it in .task) — Task 7 puts StationScreen in navigation.
8. Mark WatchLocationService @MainActor (nonisolated delegate methods hopping to main) and add a 10 s no-fix timeout that retries once, like the phone's LocationService.
9. After a refresh moves the crown programmatically, don't save that row as the remembered direction (only a user crown stop or a row tap saves).
Build both schemes. For docs/build-logs/watch-task6-fix1.txt, paste the real last 15 lines of EACH xcodebuild run separately (the TracksideWatch run must end on a watchsimulator product, not Trackside.app) plus swift test. Re-take docs/screenshots/watch-task6-list.png (with the walk time showing; Simulator location 40.8041,-73.9665). Commit "fix(watch): List/Big review fixes (W7–W10)", git push origin feat/apple-watch. Do not start Task 7.
```

### Watch Task 6 fix round 2 + Watch Task 7 (one session, two commits)

```
git pull, then read docs/superpowers/rulings-watch.md, the watch spec (Big and Places sections), and Tasks 6–7 in docs/superpowers/plans/2026-12-20-apple-watch.md.

PART A — fix (commit first, on its own):
1. W7 is still open: when the station changes A→B, BigView's onChange(of: RowsKey) runs with A's `remembered` (StationScreen's @State updates later in .onChange(of: model.station?.id)), so Big starts on A's direction and nothing corrects it. Fix it so the start index always uses the remembered direction of the station the rows belong to: e.g. BoardModel sets `remembered` in reload() in the same main-actor turn as content/snapshot (read store.watchState.directionByStation[newStation.id] there), or BigView looks it up by station ID at the moment it computes startIndex. Remove the now-redundant StationScreen onChange if you move it.
2. Put StationScreen's .onAppear / .task(id: scenePhase) on a container that doesn't switch between Color.clear and the TimelineView, so launch does one refresh, not two.
3. Simulator check: with watch-state.json directionByStation = {A: "N", B: "S"}, Big open on A, move the Simulator location to B → Big opens on B's Downtown/South row. Log the steps and result.
Commit "fix(watch): Big starts on the new station's remembered direction", push.

PART B — then implement Task 7 exactly (Places page). Wire StationScreen's showPlaces closure from the root so the "Locating…" and denied screens offer Places. Run its Mac verify with 3 places synced; save docs/screenshots/watch-task7-places.png and -place-open.png (sips -Z 1200).

For docs/build-logs/watch-task7.txt: the Part A Simulator check, then the real last 15 lines of EACH xcodebuild run (TracksideWatch ends on a watchsimulator product) and swift test. Commit "feat(watch): saved places page", git push origin feat/apple-watch. Do not start Task 8.
```

### Watch Task 7 fix round + Watch Task 8 (one session, two commits)

```
git pull, then read docs/superpowers/rulings-watch.md (W11–W13 are new), the watch spec (Watch face section), and Tasks 7–8 in docs/superpowers/plans/2026-12-20-apple-watch.md.

PART A — fixes (commit first, on its own):
1. W11: pass page visibility down from the root TabView (e.g. `isVisible: page == .nearby` / `.places`). Add it to StationScreen's and PlacesView's refresh task keys and guard every fetch and location.refresh on it. onChange(of: sync.applied) reloads Places only when visible.
2. PlacesView.reload(): keep the newer snapshot per station (compare fetchedAt; also prefer the store's copy when it's newer than memory), and reuse data under 30 s old instead of refetching (like BoardModel.reuseWithin).
3. When switching List→Big, re-read the remembered direction for the current station from store.watchState, so a direction picked inside an opened place is used on Nearby too.
4. W13: walk time only within 1 mi (1609.34 m); beyond that, distance only and no MKDirections call.
5. Simulator check: log a fetch counter, or the station snapshot file mtimes, for 2 min on Nearby, then 2 min on Places. Show that the hidden page didn't fetch.
Commit "fix(watch): refresh only the visible page; walk time within 1 mi", push.

PART B — then implement Task 8 exactly. Moving TransitProvider.load into Shared/WidgetLoader.swift must not change the iPhone widgets' behavior. Build both schemes, then do a device build + install on the iPhone (the watch app installs with it; see CLAUDE.md Commands). Save docs/screenshots/watch-task8-stack.png (sips -Z 1200). Write docs/reviews/watch-device-check.md from the task's checklist, and add these device-only items: crown steps through rows in Big; tapping empty space flips List⇄Big while row taps open that row; "near last location" appears before the first fix; swiping between Nearby and Places; the Places button on Locating…; a refresh doesn't change the remembered direction.

For docs/build-logs/watch-task8.txt: the Part A check, then the real last 15 lines of EACH xcodebuild run, devicectl install and swift test. Commit "feat(watch): Smart Stack widget and complication", git push origin feat/apple-watch.
```

### Watch Task 8 fix round

```
git pull, then read docs/superpowers/rulings-watch.md (W14 is new) and Task 8 in docs/superpowers/plans/2026-12-20-apple-watch.md. Fix only these:
1. W14: in TracksideWatchWidgets/WatchWidgets.swift, when the chosen location is nil or authorization is denied/restricted, return a no-location entry (rectangular "Open Trackside to find nearby stations", circular "--", reload in 15 min) without calling WidgetLoader.load. Don't change Shared/WidgetLoader.swift or SourceResolver.
2. An opened place's StationScreen must not clear the shared live fix on its first refresh: only a real app activation (scenePhase inactive/background → active) clears it. Swiping pages or opening/closing a place keeps it.
3. Watch widget rail times in .clockOnly: show the track like the phone does (USFormat.railTime), use the phone's 0.5 dim opacity, and fix the doc comment so it matches what the code does.
4. Remove NSLocationWhenInUseUsageDescription from the watch widget extension (Info.plist and project.yml).
Build both schemes. For docs/build-logs/watch-task8-fix1.txt, paste the real last 15 lines of each xcodebuild run plus swift test, then add a short note on how you checked item 1. One way: a DEBUG preview or unit-style check of the provider's entry with no stored fix and with a 10-min-old stored fix. Commit "fix(watch): widgets use the 5-min location rule; keep live fix across pages", git push origin feat/apple-watch.
```

### Watch final fixes (before merge)

```
git pull, then read docs/superpowers/rulings-watch.md (W15–W17 are new). Fix only these, in one commit:
1. W15, in TracksideWatch/WatchLocationService.swift, StationScreen.swift and TracksideWatchApp.swift:
   - Remove clearOnNextRefresh and add an `isActive` flag.
   - appLeftForeground() sets isActive = false, live = nil and cancels the timeout.
   - refresh() starts with `guard isActive, authorized`.
   - received() always calls updateLastKnownLocationIfNewer, but sets `live` only while isActive.
   - The refresh loop uses `do { try await Task.sleep(...) } catch { break }` (no refresh after cancellation).
   - onChange(of: location.status) refreshes only when active.
   - TracksideWatchApp uses .onChange(of: scenePhase, initial: true). appBecameActive() sets isActive = true and calls refresh() itself, because a child .task can start before it.
2. W16: WidgetCenter.shared.reloadAllTimelines() after applySync returns true (WatchSyncReceiver), when the resolved Auto station.id changes in BoardModel, and on the first live fix of each activation.
3. W17: add a minimal PrivacyInfo.xcprivacy to TracksideWatch and TracksideWatchWidgets (copy the phone targets' format; tracking false, no collected data, empty accessed-API list) and include them in project.yml.
4. Already committed on the Pi, just build it: the circular complication shows the TracksideGlyph template image (TracksideWatchWidgets/Assets.xcassets) instead of "--" when there's no time. Confirm xcodegen picks up the asset catalog. Save a Simulator or preview render of the circular complication in the no-location state to docs/screenshots/watch-complication-glyph.png.
Build both schemes plus the iPhone device build and install (see CLAUDE.md), with the watch paired. For docs/build-logs/watch-final.txt, paste the real last 15 lines of each xcodebuild run, devicectl install and swift test, plus a Simulator check for item 1: launch on Nearby with a live fix, background the app via simctl (or launch another app), wait 6 min, return, and confirm "Locating…" or "near last location" shows, never a board labelled as live from the old fix. Commit "fix(watch): live fix never survives backgrounding; reload watch face; privacy manifests", git push origin feat/apple-watch.
```
