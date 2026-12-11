# Place Address Search Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The place editor gets an address/place search with suggestions that moves the pin, and the station
follows the pin when it is too far.

**Architecture:** A pure rule in TracksideCore (`PlacePin.station(afterPinAt:…)`) decides the station after the pin
moves, with tests. The app gets a small `@Observable` wrapper around `MKLocalSearchCompleter` and `MKLocalSearch`
(`AddressSearch`), plus a field and a suggestion list in `PlaceEditorView`'s Location section.

**Tech Stack:** Swift 6, SwiftUI, MapKit (`MKLocalSearchCompleter`, `MKLocalSearch`), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-11-place-address-search-design.md`

## Global Constraints

- No server and no API key: only Apple's MapKit. No new permissions; location stays When In Use.
- Field placeholder: "Search address or place". At most 5 suggestions, each a title and a subtitle. Empty or
  failed results: one row, "No matches".
- The station rule lives in TracksideCore, with a failing test first. The search UI is app-only.
- Only a coordinate is saved: no address text in `SavedPlace`.
- Never hand-edit `.xcodeproj`: run `xcodegen generate` after adding a file.
- Commit with a pathspec (`git commit -- <files>`): Norman's staged screenshot renames must stay out.

## Review Focus

1. A pin moved within the radius of the current station must keep the station **and** its route and direction
   choices. Resetting the routes only happens when the station actually changes. (Task 2 wiring; core test
   `keepsStationNearPin` covers the rule.)
2. Fast typing must not show stale suggestions from an older query once a newer one has returned. Use the
   completer's own `queryFragment` updates, never a parallel search per keystroke.
3. Tapping a suggestion while offline, or one whose lookup returns no map item: the pin stays, and "No matches" shows.
4. With Systems narrowed (e.g. PATH off), the new station must come from enabled systems only (core test
   `respectsModes`).
5. Clearing the field hides the list. A stale list must not stay under an empty field.

---

### Task 1: Core rule — station after the pin moves

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Places/SavedPlace.swift` (inside `enum PlacePin`)
- Test: `TracksideCore/Tests/TracksideCoreTests/SavedPlaceTests.swift` (inside `PlacePinTests`)

**Interfaces:**
- Consumes: `PlacePin.movesToStation(pinLatitude:pinLongitude:station:radiusMeters:)` (exists),
  `StationCatalog.nearest(latitude:longitude:modes:limit:)`.
- Produces: `public static func station(afterPinAt latitude: Double, _ longitude: Double, current: Station?,
  catalog: StationCatalog, modes: Set<Mode>, radiusMeters: Double) -> Station?`.
  It returns `current` when that station is within `radiusMeters` of the pin. Otherwise it returns the nearest
  station in `modes`, or `current` if `modes` gives none.

- [ ] **Step 1: Write the failing tests** (Newport `path-NEW` is at 40.727, -74.0338; complex-441 is 110 St)

```swift
@Test func keepsStationNearPin() {
    let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                             modes: Set(Mode.allCases), radiusMeters: 243.84)
    #expect(s?.id == "path-NEW")
}
@Test func farStationSwitchesToNearest() {
    let home = StationCatalog.bundled.station(id: "complex-441")!
    let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: home, catalog: .bundled,
                             modes: Set(Mode.allCases), radiusMeters: 243.84)
    #expect(s?.id == "path-NEW")
}
@Test func noStationPicksNearest() {
    let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: nil, catalog: .bundled,
                             modes: Set(Mode.allCases), radiusMeters: 243.84)
    #expect(s?.id == "path-NEW")
}
@Test func respectsModes() {
    let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                             modes: [.subway], radiusMeters: 243.84)
    #expect(s?.mode == .subway)
}
@Test func noModesKeepsCurrent() {
    let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                             modes: [], radiusMeters: 1)
    #expect(s?.id == "path-NEW")
}
```

Note on `respectsModes`: Newport passes the radius check, but it isn't in `modes`. The rule must therefore treat
a current station outside `modes` as needing replacement. It keeps `current` only when
`modes.contains(current.mode)` (or `modes` is empty) **and** the station is within the radius.

- [ ] **Step 2: Run the tests and watch them fail**

Run: `cd TracksideCore && swift test --filter PlacePinTests`
Expected: a compile error, "type 'PlacePin' has no member 'station'".

- [ ] **Step 3: Implement `PlacePin.station(afterPinAt:…)`.** It reuses `movesToStation` for the distance check,
  and `nearest(..., limit: 1)` for the replacement.

- [ ] **Step 4: Run the whole suite.**

Run: `cd TracksideCore && swift test`
Expected: all pass, 234 tests (229 plus 5).

- [ ] **Step 5: Commit.** Also update the test count in `CLAUDE.md` (229 → 234).

```bash
git add -- TracksideCore/Sources/TracksideCore/Places/SavedPlace.swift TracksideCore/Tests/TracksideCoreTests/SavedPlaceTests.swift CLAUDE.md docs/superpowers/specs/2026-12-11-place-address-search-design.md docs/superpowers/plans/2026-12-11-place-address-search.md
git commit -m "feat(core): station follows a moved place pin" -- <same files>
```

### Task 2: Address search in the place editor

**Files:**
- Create: `Trackside/AddressSearch.swift`
- Modify: `Trackside/PlaceEditorView.swift` (the Location section, plus a pin-moved handler)
- Log: `docs/build-logs/address-search.txt` (the last 15 lines of xcodegen, xcodebuild and swift test)

**Interfaces:**
- Consumes: `PlacePin.station(afterPinAt:_:current:catalog:modes:radiusMeters:)` from Task 1.
- Produces, app-only:
  - `@MainActor @Observable final class AddressSearch: NSObject, MKLocalSearchCompleterDelegate` with:
    - `var query: String`, which sets `completer.queryFragment`; empty clears the results
    - `private(set) var results: [MKLocalSearchCompletion]`, the first 5
    - `private(set) var noMatches: Bool`
    - `func coordinate(for: MKLocalSearchCompletion) async -> CLLocationCoordinate2D?`, which uses
      `MKLocalSearch(request: .init(completion:))` and returns the first map item's location, or nil on error
      or when there is none
  - The completer is set up with:
    - `resultTypes = [.address, .pointOfInterest]`
    - `region` set to the NYC area, centered at 40.73, -73.95 and spanning 60 km (the editor's default
      center)

- [ ] **Step 1: Write `AddressSearch`.** The delegate callbacks are `nonisolated` and hop to the main actor. A
  failure sets `results = []` and `noMatches = true`.

- [ ] **Step 2: Wire it into the editor.** Above the `Map` in the Location section, add:
  - a `TextField("Search address or place", text: $search.query)`
  - under it, while `!search.query.isEmpty`, one button row per result (title, then the subtitle in secondary
    style), or a "No matches" row

  Tapping a row:
  1. awaits `coordinate(for:)`; nil → set `noMatches = true` and stop
  2. sets `draft.coordinate` and `camera = .region(Self.region(c))`
  3. clears the query
  4. calls `PlacePin.station(afterPinAt:…)` with `modes: model.settings.filterModes(nil)` and
     `radiusMeters: model.settings.favoritesRadiusMeters`. If the returned id differs from `draft.stationID`,
     set it and reset `directions = [.north, .south]` and `hiddenNorth`/`hiddenSouth` to empty, just as a
     station tap does today. If it is the same, leave the routes alone (Review Focus 1).

- [ ] **Step 3: Build and verify.**

Run: `xcodegen generate && xcodebuild -scheme Trackside -destination 'generic/platform=iOS' -allowProvisioningUpdates DEVELOPMENT_TEAM=DZRPJF9JB6 CODE_SIGN_STYLE=Automatic -derivedDataPath <scratch>/dd build`
Expected: `** BUILD SUCCEEDED **`, with no new warnings in `AddressSearch.swift` or `PlaceEditorView.swift`.
Then run `cd TracksideCore && swift test`. Expected: 234 pass. Save the tails to
`docs/build-logs/address-search.txt`.

- [ ] **Step 4: Install on the phone** (`devicectl ... install app`, retrying once). Norman checks on the phone:
  1. In Saved → Work NJ, type an office address, see the suggestions, and tap one. The pin moves and the
     station stays Newport, with its routes kept.
  2. In a new place made at home, search a Jersey City address. The station becomes the nearest one there.
  3. Typing gibberish shows "No matches".

- [ ] **Step 5: Commit** `Trackside/AddressSearch.swift`, `Trackside/PlaceEditorView.swift` and
  `docs/build-logs/address-search.txt` with a pathspec. Message: `feat(app): search an address to place a pin`.
