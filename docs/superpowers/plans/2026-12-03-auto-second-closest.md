# Auto (2nd closest) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a widget source "Auto (2nd closest)" that shows whatever Auto would have picked next, so two widgets never show the same station.

**Architecture:** New `WidgetSource.autoSecond` case. `SourceResolver.resolveAuto` gains a `rank` (0 = Auto, 1 = 2nd closest) and walks one ranked candidate list: in-range saved places in list order, then nearest stations, skipping stations already in the list. The widget picker gets one new entity `auto-2nd`.

**Tech Stack:** Swift 6, Swift Testing (`TracksideCore`), WidgetKit + App Intents, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-03-auto-second-closest-design.md`

## Global Constraints

- Plain Auto behavior unchanged: all 198 existing `swift test` tests stay green.
- TracksideCore change needs a failing test first (CLAUDE.md).
- No per-system 2nd-closest variants; `.autoSecond` carries no mode.
- Only plain Auto writes `store.lastUsedPlaceID`.
- Entity ID `auto-2nd`, title "Auto (2nd closest)", subtitle "Next saved place or station after Auto", listed right after `auto`. Place icon "➤".
- Simulator runs in the background via `simctl` only; widget Edit-mode steps go to Norman as written instructions.
- Last 15 lines of each verify command (xcodegen, xcodebuild, swift test) saved to `docs/build-logs/auto-second.txt`.

## Review Focus

1. Auto's own result changes after the refactor (e.g. place-in-range case stops writing `lastUsedPlaceID`) → existing tests cover it; run the full suite, not just new tests.
2. 2nd widget repeats Auto's station because a saved place's station is also the nearest station → `secondSkipsInRangePlaceStation`.
3. Two saved places on the same station → 2nd shows that station twice → `secondCountsSameStationPlacesOnce`.
4. 2nd widget with only a stored `lastKnownLocation` (widget got no fix) shows setup instead of a station → `secondUsesLastKnownLocation`.
5. Saved place in range whose system is off in Settings is counted as a candidate → `secondSkipsPlaceWithDisabledSystem`.

---

### Task 1: Ranked Auto resolution in TracksideCore

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift` (enum at line 3, `resolve` at 37–50, `resolveAuto` at 52–94)
- Test: `TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift` (append; reuse its private `makeStore`, `loc`, `home`, `board`, `resolve`, `farAway`, `catalog`)

**Interfaces:**
- Produces: `WidgetSource.autoSecond` (new case, no associated value). `SourceResolver.resolve(.autoSecond, …)` returns `.board`, `.vacation`, or `.needsSetup` (never `.systemOff`).

- [ ] **Step 1: Write the failing tests** (append to `WidgetSourceTests.swift`)

```swift
private func autoStations(_ l: CodableLocation, limit: Int) -> [Station] {
    catalog.nearest(latitude: l.latitude, longitude: l.longitude,
                    modes: AppSettings().effectiveAutoModes, limit: limit).map(\.station)
}

@Test func secondWithNoPlacesIsSecondNearestStation() throws {
    let l = loc()
    let b = try #require(board(resolve(l, makeStore(), source: .autoSecond)))
    #expect(b.station.id == autoStations(l, limit: 2)[1].id)
    #expect(b.place == nil)
}

@Test func secondSkipsInRangePlaceStation() throws {
    let store = makeStore()
    store.savedPlaces = [home()]
    let l = loc(dLat: 0.0018)
    #expect(board(resolve(l, store))?.station.id == "complex-441")
    let b = try #require(board(resolve(l, store, source: .autoSecond)))
    let expected = try #require(autoStations(l, limit: 5).first { $0.id != "complex-441" })
    #expect(b.station.id == expected.id)
    #expect(b.place == nil)
}

@Test func secondIsSecondInRangePlace() throws {
    let store = makeStore()
    let other = try #require(autoStations(loc(), limit: 5).first { $0.id != "complex-441" })
    let h = home()
    let p2 = SavedPlace(name: "Work", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                        stationID: other.id, direction: .north)
    store.savedPlaces = [h, p2]
    #expect(board(resolve(loc(), store))?.place?.id == h.id)
    #expect(board(resolve(loc(), store, source: .autoSecond))?.place?.id == p2.id)
}

@Test func secondCountsSameStationPlacesOnce() throws {
    let store = makeStore()
    let a = home()
    let b2 = SavedPlace(name: "Home 2", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                        stationID: "complex-441", direction: .north)
    store.savedPlaces = [a, b2]
    let b = try #require(board(resolve(loc(), store, source: .autoSecond)))
    #expect(b.station.id != "complex-441")
    #expect(b.place == nil)
}

@Test func secondSkipsPlaceWithDisabledSystem() throws {
    let store = makeStore()
    let pathStation = try #require(catalog.nearest(latitude: homeLat, longitude: homeLon,
                                                   mode: .path, limit: 1).first?.station)
    let p = SavedPlace(name: "PATH", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                       stationID: pathStation.id, direction: .north)
    store.savedPlaces = [home(), p]
    var s = AppSettings()
    s.enabledModes.remove(.path)
    let b = try #require(board(resolve(loc(), store, s, source: .autoSecond)))
    #expect(b.place?.id != p.id)
    #expect(b.station.mode != .path)
}

@Test func secondDoesNotWriteLastUsedPlace() {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h, SavedPlace(name: "Home 2", latitude: homeLat, longitude: homeLon,
                                       radiusMeters: 241.4, stationID: "complex-441", direction: .north)]
    _ = resolve(loc(), store, source: .autoSecond)
    #expect(store.lastUsedPlaceID == nil)
}

@Test func secondWithNoLocationIgnoresLastUsedPlace() {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    store.lastUsedPlaceID = h.id
    guard case .needsSetup = resolve(nil, store, source: .autoSecond) else {
        Issue.record("expected needsSetup"); return
    }
}

@Test func secondUsesLastKnownLocation() throws {
    let store = makeStore()
    store.lastKnownLocation = loc()
    let b = try #require(board(resolve(nil, store, source: .autoSecond)))
    #expect(b.station.id == autoStations(loc(), limit: 2)[1].id)
}

@Test func secondFollowsAutoIntoVacation() {
    guard case .vacation = resolve(farAway, makeStore(), source: .autoSecond) else {
        Issue.record("expected vacation"); return
    }
}
```

`homeLat`/`homeLon` are file-private constants already in the test file. If `enabledModes` isn't `var`, set it the way existing tests do (grep `enabledModes` in the test file).

- [ ] **Step 2: Run to verify they fail**

Run: `cd TracksideCore && swift test 2>&1 | tail -15`
Expected: build error, `type 'WidgetSource' has no member 'autoSecond'`.

- [ ] **Step 3: Implement in `WidgetSource.swift`**

- Add `case autoSecond` to `WidgetSource`.
- In `resolve`: `.auto(let mode)` → `resolveAuto(mode: mode, rank: 0, …)`; `.autoSecond` → `resolveAuto(mode: nil, rank: 1, …)`.
- Change `resolveAuto(mode:location:store:catalog:settings:)` to take `rank: Int` after `mode`. With a location (`location ?? store.lastKnownLocation`):

```
candidates = []          // [ResolvedBoard]
for place in places in range (same filter + placeBoard as today):
    if candidates has same station.id: skip
    append; if candidates.count > rank:
        if rank == 0 { store.lastUsedPlaceID = place.id }
        return .board(candidates[rank])
vacation check exactly as today → return .vacation(fallback: same as today)
for n in catalog.nearest(…, modes: allowed, limit: rank + 1 + candidates.count):
    skip if candidates has same station.id
    append ResolvedBoard(station:, direction: nil, allowedRoutes: nil, place: nil, meters:)
    if candidates.count > rank: return .board(candidates[rank])
```

  Without a location: the `lastUsedPlaceID` fallback runs only when `rank == 0`; otherwise `.needsSetup`. The `.systemOff` guard stays as is (never hit for `.autoSecond` since mode is nil).

- [ ] **Step 4: Run all core tests**

Run: `cd TracksideCore && swift test 2>&1 | tail -15`
Expected: `Test run with 207 tests in 19 suites passed`.

- [ ] **Step 5: Commit**

```bash
git add TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift
git commit -m "feat(core): Auto (2nd closest) widget source" -- TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift
```

(The `--` pathspec keeps unrelated staged changes, like the screenshot renames, out of the commit.)

### Task 2: Widget picker entry, verify, ship

**Files:**
- Modify: `TracksideWidgets/ConfigIntent.swift` (doc comment line 18, `autos` at 34–40, `widgetSource` at 60–72)
- Modify: `TracksideWidgets/TransitEntry.swift:57` (`placeIcon` switch)
- Create: `docs/build-logs/auto-second.txt`
- Modify: `CLAUDE.md` (test count "102 tests" → current count)

**Interfaces:**
- Consumes: `WidgetSource.autoSecond` from Task 1.

- [ ] **Step 1: Wire the entity**

- `autos`: insert `SourceEntity(id: "auto-2nd", title: "Auto (2nd closest)", subtitle: "Next saved place or station after Auto")` right after `auto`.
- `widgetSource`: `case "auto-2nd": return .autoSecond`.
- Doc comment: add `auto-2nd` to the ID list.
- `TransitEntry.placeIcon`: `case .auto, .autoSecond: return "➤"`.

- [ ] **Step 2: Build**

Run: `xcodegen generate && xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build 2>&1 | tail -15`
Expected: `** BUILD SUCCEEDED **`. Save the last 15 lines of `xcodegen`, `xcodebuild` and `swift test` to `docs/build-logs/auto-second.txt`.

- [ ] **Step 3: Simulator verify (background)**

Boot with `xcrun simctl boot <UDID>`, install, launch, `xcrun simctl location <UDID> set 40.7995,-73.9516`. Then hand Norman these steps (no synthetic taps):

1. Long-press home screen → Edit → Add Widget → Trackside → Medium → Add.
2. Repeat for a second Medium widget.
3. Long-press the second → Edit Widget → Show → "Auto (2nd closest)".
4. Expect: two different stations; both titled with the ➤ icon.

Take `xcrun simctl io <UDID> screenshot` after Norman confirms, and attach the path in the report.

- [ ] **Step 4: Update CLAUDE.md test count, commit, push**

```bash
git add TracksideWidgets/ConfigIntent.swift TracksideWidgets/TransitEntry.swift docs/build-logs/auto-second.txt CLAUDE.md
git commit -m "feat(widgets): Auto (2nd closest) in the widget picker"
git push origin master
```

Use `git commit -- <paths>` if unrelated changes are staged (screenshot renames were staged at plan time).
