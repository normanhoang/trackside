# Auto (2nd closest) prefers different trains — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 2nd closest shows the nearest station with at least one train Auto's station doesn't have.

**Architecture:** In `SourceResolver.resolveAuto`, rank 1 only: build reference routes R from
Auto's pick and the fresh `autoShown` station (catalog routes), search the nearest 30 stations
for the first adding a route not in R; none → today's pick.

**Tech Stack:** Swift 6, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-06-auto-second-different-trains-design.md`

## Global Constraints

- Plain Auto (rank 0) unchanged; vacation, no-location, `systemOff`, `lastUsedPlaceID` unchanged.
- "Different" = `Set(candidate.routes).subtracting(R)` non-empty (Norman's B).
- R uses full `Station.routes`; a place's hidden routes are not subtracted.
- Search limit 30 stations in Auto's allowed modes, named constant `differentTrainsSearchLimit = 30`.
- Failing test first (CLAUDE.md).

## Review Focus

1. Auto shows an in-range saved place → R is that place's station routes, not the place's shown routes (test `secondCountsHiddenRoutesAsAutos`).
2. Fresh `autoShown` station ID not in catalog (removed station) → ignored for R, no crash.
3. Stale `autoShown` (> 1 h) → its routes are not in R.
4. No station within 30 adds a train → plain 2nd closest, never `.needsSetup` (test `secondFallsBackWhenNoStationAddsTrains`).
5. Mixed modes: Auto on subway, a PATH station is nearer than any new-subway-train station → PATH counts as different.

---

### Task 1: Core rule + tests

**Files:** Modify `TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift` (`resolveAuto`),
`TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift`.

**Interfaces:** none new public. `resolveAuto` gains the R filter inside the rank-1 path.

Facts from the bundled catalog (test location `loc()` ≈ complex-441):
complex-441 110 St–Malcolm X Plaza 2/3; complex-440 116 St 2/3 (383 m);
complex-155 Cathedral Pkwy (110 St) B/C (559 m); complex-89 Cleveland St J → nearest
complex-88 Norwood Av J/Z (419 m); mnr-1 Grand Central has every MNR route.

- [ ] **Step 1: New failing tests** (append to the 2nd-closest section)

```swift
@Test func secondAtHomeSkipsSameTrainsStation() throws {
    let b = try #require(board(resolve(loc(), makeStore(), source: .autoSecond)))
    #expect(b.station.id == "complex-155")   // not complex-440 (2/3 again)
}

@Test func secondAcceptsPartialOverlap() throws {
    let s = try #require(catalog.station(id: "complex-89"))
    let l = CodableLocation(latitude: s.latitude, longitude: s.longitude, at: t0)
    #expect(board(resolve(l, makeStore(), source: .autoSecond))?.station.id == "complex-88")  // J/Z adds Z
}

@Test func secondExcludesAutoShownStationsTrains() throws {
    // Auto last showed Cathedral Pkwy B/C: B/C now count as Auto's, so 116 St B/C is skipped too.
    let store = makeStore()
    store.autoShown = AutoShown(stationID: "complex-155", at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: loc(), store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0)
    let id = try #require(board(r)?.station.id)
    #expect(!["complex-440", "complex-155", "complex-154"].contains(id))
    let routes = Set(try #require(catalog.station(id: id)).routes)
    #expect(!routes.subtracting(["2", "3", "B", "C"]).isEmpty)
}

@Test func secondCountsHiddenRoutesAsAutos() throws {
    let store = makeStore()
    store.savedPlaces = [home(hidden: ["3"])]
    #expect(board(resolve(loc(), store, source: .autoSecond))?.station.id == "complex-155")
}

@Test func secondFallsBackWhenNoStationAddsTrains() throws {
    var s = AppSettings()
    s.autoModes = [.mnr]; s.enabledModes.insert(.mnr)
    let gc = try #require(catalog.station(id: "mnr-1"))
    let l = CodableLocation(latitude: gc.latitude, longitude: gc.longitude, at: t0)
    let near = catalog.nearest(latitude: l.latitude, longitude: l.longitude, modes: [.mnr], limit: 2).map(\.station)
    #expect(near[0].id == "mnr-1")
    #expect(board(resolve(l, makeStore(), s, source: .autoSecond))?.station.id == near[1].id)
}
```

- [ ] **Step 2:** `swift test 2>&1 | tail -20` → expect `secondAtHomeSkipsSameTrainsStation`, `secondExcludesAutoShownStationsTrains`, `secondCountsHiddenRoutesAsAutos` FAIL (they get complex-440); the partial-overlap and fallback tests may already pass (ledger which).
- [ ] **Step 3: Implement** in `resolveAuto`, rank 1, after the vacation check, replacing nothing for rank 0:
  - `autoPick` = `candidates.first` (the in-range place board) or the nearest station in `allowed`.
  - `R = Set(autoPick.station.routes) ∪ Set(catalog.station(id: skipStationID)?.routes ?? [])`.
  - Scan `catalog.nearest(..., modes: allowed, limit: differentTrainsSearchLimit)` in order; skip `autoPick.station.id` and `skipStationID`; return the first whose routes aren't ⊆ R as `.board(ResolvedBoard(station:, direction: nil, allowedRoutes: nil, place: nil, meters:))`.
  - None found → fall through to the existing station loop unchanged.
- [ ] **Step 4: Update existing tests** whose expectation was "2nd nearest at home" (now complex-155), ledgering each:
  `secondWithNoPlacesIsSecondNearestStation`, `secondSkipsInRangePlaceStation`, `secondIgnoresOtherInRangePlaces` (its "Work" place station = complex-440, so expect complex-155), `secondUsesLastKnownLocation`, `secondIgnoresStaleAutoShown`, `secondWithAutoShownEqualToAutoPickIsSecondNearest`. Rename where the name now lies (e.g. `…IsSecondNearestStation` → `…SkipsSameTrains`). `secondSkipsFreshAutoShown` should still pass. Don't weaken any assertion beyond the station ID.
- [ ] **Step 5:** `swift test` → all pass; count = 215 + 5 = 220.
- [ ] **Step 6:** Commit `feat(core): 2nd closest prefers a station with different trains` (pathspec only).

### Task 2: Docs, install, ship

- [ ] **Step 1:** CLAUDE.md test count → 220. Update the 2nd-closest spec's Behavior with one line pointing to this spec. Simulator build → `** BUILD SUCCEEDED **`; last 15 lines of xcodebuild + swift test → `docs/build-logs/different-trains.txt`.
- [ ] **Step 2:** Generic-device build + `devicectl` install (retry once). Norman checks at home: 2nd closest / Nearest Two bottom = Cathedral Pkwy (B/C).
- [ ] **Step 3:** Commit `docs: different-trains rule, build log` (pathspec only). Push `master` (includes the Nearest Two commits) after Norman confirms both.
