# Mac handoff: Tasks 9–13

You run Claude Code on the Mac, one task per session. After each push, Hermes
on the Pi pulls the branch, reviews the diff against the plan, and sends back
any fixes.

## One-time setup (~5 min)

```bash
brew install xcodegen                      # skip if `xcodegen --version` works
cd ~/repos 2>/dev/null || mkdir -p ~/repos && cd ~/repos
git clone https://github.com/normanhoang/nyc_transit_widget.git
cd nyc_transit_widget && git checkout feat/v1
cd TransitCore && swift test && cd ..      # expect: 102 tests passed
```

## Build evidence (every task)

The Pi can't run Xcode, so each task commits its proof:
`docs/build-logs/taskN.txt` holds the last 15 lines of each verify command
(xcodegen, xcodebuild, swift test), so Hermes can check it from the Pi.

## Each task

1. Open a fresh `claude` session in `~/repos/nyc_transit_widget`.
2. Paste the prompt for that task, shown below.
3. When it says it pushed, message Hermes: **"task N pushed"**.
4. Wait for the review. If Hermes sends fixes, paste them into the same Claude
   session.

### Task 9 — Xcode project

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 9 in docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md. Implement Task 9 exactly. Run its Mac verify step (xcodegen generate, Simulator build, and swift test in TransitCore) and paste the last lines of each output in your reply. Commit "feat(ios): xcodegen project, app + widget targets" and git push origin feat/v1. Do not start Task 10.
```

### Task 10 — App screens + Settings

```
Read CLAUDE.md, docs/superpowers/rulings.md, the Settings section of docs/superpowers/specs/2026-11-19-nyc-transit-widget-design.md, and Task 10 in the plan. Implement Task 10, including the Settings screen bullet. Use TransitCore's public API; do not reimplement logic it already has. Run Task 10's Mac verify steps in the Simulator (custom location 40.7995, -73.9516) and take one Simulator screenshot each of Nearby, Saved, and Settings into docs/screenshots/task10-*.png. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task10.txt. Commit "feat(ios): app screens and settings", push origin feat/v1. Do not start Task 11.
```

### Task 11 — Widgets

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 11 in the plan, including the "Settings in widgets" bullet. Implement it. Run Task 11's Mac verify steps (each widget family in the Simulator, plus advancing the clock 3 min and 11 min) and save Simulator screenshots into docs/screenshots/task11-*.png. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task11.txt. Commit "feat(widgets): home + lock screen widgets", push origin feat/v1. Do not start Task 12.
```

### Task 12 — Live Activity

```
Read CLAUDE.md, docs/superpowers/rulings.md, and Task 12 in the plan. Implement it. Build and install on the iPhone (see CLAUDE.md Commands). Leave the device verify step to Norman, but list exactly what he should check. Write the last 15 lines of each verify command's output (xcodegen generate, xcodebuild, swift test) to docs/build-logs/task12.txt. Commit "feat(widgets): live activity", push origin feat/v1.
```

### Rail R3 — LIRR/Metro-North in the app

```
git pull, then read CLAUDE.md, docs/superpowers/rulings.md (through R17), docs/superpowers/specs/2026-11-21-railroads-design.md, and Task R3 in docs/superpowers/plans/2026-11-21-railroads.md. Implement Task R3 exactly. Run its Mac verify steps (Simulator in the background per CLAUDE.md), save the screenshots it names to docs/screenshots/rail3-*.png downscaled to at most 1000 px tall (sips -Z 1000), and write the last 15 lines of xcodegen, xcodebuild and swift test to docs/build-logs/rail3.txt. Commit "feat(ios): LIRR and Metro-North in the app" and push origin feat/v1. Do not start R4.
```

### Rail R4 — railroad widgets + Live Activity

```
git pull, then read CLAUDE.md, docs/superpowers/rulings.md, and Task R4 in docs/superpowers/plans/2026-11-21-railroads.md. Implement Task R4 exactly. Run its Mac verify steps, including the device build and install. Write the on-device checklist from the task into docs/reviews/railR4-device-check.md, save the logs to docs/build-logs/rail4.txt and any screenshots (downscaled, sips -Z 1000) to docs/screenshots/rail4-*.png. Commit "feat(widgets): LIRR and Metro-North widgets and Live Activity" and push origin feat/v1.
```

### Task 13 — README + device install

```
git pull, then read CLAUDE.md and Task 13 in docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md (the 2026-11-19 plan). Write README.md as described, and also cover: the four systems (Subway, PATH, LIRR, Metro-North) and the Systems / Auto widgets include settings, where the docs live (spec, railroads spec, plans, rulings, MAC_HANDOFF), and that docs/superpowers/ holds the design history. Keep it under 150 lines and US units. Do a fresh device build, install and launch on the iPhone. Write the last 15 lines of xcodegen, xcodebuild (device), devicectl install and swift test to docs/build-logs/task13.txt. Commit "docs: README" and push origin feat/v1.
```

## What Norman checks on the iPhone after Task 12/13

- Home widget pinned downtown at 110 St: are the next 2/3 times within 1 min
  of the platform countdown clock?
- Track a train: does the lock screen card count down every second, show `--`
  after 11 min locked, and disappear after the train time?
