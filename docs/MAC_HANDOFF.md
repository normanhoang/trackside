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
