# Nearest Two widget (Large) — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Large-only "Nearest Two" widget: Auto board on top, Auto (2nd closest) below.

**Architecture:** `TransitProvider.load`'s per-source work moves into a shared
`WidgetLoader.load(source:recordAutoShown:log:)`; Trains calls it once, the new
`NearestTwoProvider` calls it for `.auto(mode: nil)` then `.autoSecond` and merges
the two timelines into `NearestTwoEntry`s.

**Tech Stack:** Swift 6, WidgetKit, SwiftUI.

**Spec:** `docs/superpowers/specs/2026-12-03-nearest-two-widget-design.md`

## Global Constraints

- No TracksideCore change; `swift test` stays at 215 passing.
- Trains widget behavior unchanged (same entries, reload policy, log, `autoShown` write).
- Kind `"NearestTwoWidget"`, `StaticConfiguration`, `.supportedFamilies([.systemLarge])`.
- Gallery name "Nearest Two", description "Closest and 2nd-closest stations, stacked."
- `autoShown` written only on timeline reloads (not snapshots), only by the top half.
- Each half: `MediumView(entry:, size: .medium)` (4 rows); one `homeScreenStyle` for the widget.

## Review Focus

The widget target has no test target; these are checked by the reviewer and the
on-phone look, not unit tests.

1. Halves' timelines have different dates (one stale, starting at now; one fresh) → at every merged date each half shows its latest entry ≤ that date, never a future one.
2. One half has no station (`needsSetup`) → its single entry (at now) is used for all merged dates; reload = earlier of the two (≤ 15 min).
3. Bottom loaded before top writes `autoShown` → must not happen: top is awaited first.
4. Both halves resolve to vacation with nil fallback → two "No transit nearby" message halves, no crash, layout splits evenly.
5. Trains widget refactor changes the log family or the `recordAutoShown` gate → diff must keep `snapshot()` without recording and `timeline()` with it.

---

### Task 1: Extract shared loader (no behavior change)

**Files:** Modify `TracksideWidgets/TransitProvider.swift`.

**Interfaces:**
- Produces: `enum WidgetLoader { static func load(source: WidgetSource, recordAutoShown: Bool = false, log: (Station?, WidgetLogEntry.Path, StationSnapshot?, Double?) -> Void = { _,_,_,_ in }) async -> Timeline<TransitEntry> }` (same file, body = today's `load` minus the intent→source line; `reuseWithin` and `currentLocation()` move with it).
- `TransitProvider.load(_ configuration:…)` becomes a one-line call with `(configuration.source ?? .auto).widgetSource`.

- [ ] **Step 1:** Move the code as above; no logic edits.
- [ ] **Step 2:** `xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build 2>&1 | tail -3` → `** BUILD SUCCEEDED **`.
- [ ] **Step 3:** Commit `refactor(widgets): share one loader across widget kinds` (pathspec only).

### Task 2: Nearest Two widget, docs, ship

**Files:** Create `TracksideWidgets/NearestTwoWidget.swift`; modify `TracksideWidgets/WidgetBundle.swift`, `CLAUDE.md` (mention the second widget kind if CLAUDE.md lists widgets; otherwise leave it), `docs/build-logs/nearest-two.txt`.

**Interfaces:**
- Consumes: `WidgetLoader.load` (Task 1).
- Produces: `struct NearestTwoEntry: TimelineEntry { let date: Date; let top: TransitEntry; let bottom: TransitEntry }`, `NearestTwoProvider: TimelineProvider`, `NearestTwoWidget: Widget`.

- [ ] **Step 1: Provider.**
  - `placeholder` → both halves `.placeholder`. `getSnapshot` → load both with `recordAutoShown: false`, first entries.
  - `getTimeline` → `let top = await WidgetLoader.load(source: .auto(mode: nil), recordAutoShown: true, log: …)`, then `bottom` with `.autoSecond`, `recordAutoShown: false`. Log closure same shape as `TransitProvider.timeline` with family `"large"`.
  - Merge: dates = sorted union of both entry dates; for each date, each half = last entry with `date <= d` (fall back to its first entry). Entry dates are each half's own; policy `.after(min(topReload, bottomReload))`, read from `Timeline.policy` — if reading the policy enum is awkward, have `WidgetLoader.load` also return the reload `Date` (record a ruling).
- [ ] **Step 2: View + widget.** `VStack(spacing: 0) { MediumView(entry: top); Divider().opacity(0.4).padding(.vertical, 8); MediumView(entry: bottom) }.homeScreenStyle(top.settings)`. `homeScreenStyle` is `private` in `TransitWidget.swift`: make it `fileprivate`→internal (drop `private`). Add `NearestTwoWidget()` to the bundle after `TransitWidget()`.
- [ ] **Step 3: Verify.** `xcodegen generate`; Simulator build → `** BUILD SUCCEEDED **`; `cd TracksideCore && swift test` → `215 tests … passed`. Save last 15 lines of each to `docs/build-logs/nearest-two.txt`.
- [ ] **Step 4:** Install on Norman's iPhone; he adds Nearest Two (Large) and checks: top = Auto's station, bottom differs, both tick each minute, ↻ works. Trains widgets unchanged.
- [ ] **Step 5:** Commit `feat(widgets): Nearest Two large widget` (pathspec only); push `master` after Norman confirms.
