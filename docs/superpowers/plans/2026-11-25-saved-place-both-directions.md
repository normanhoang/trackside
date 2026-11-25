# Saved Places in Both Directions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A saved place can show uptown, downtown or both. Each direction keeps its own route checks, and boards list checked trains soonest first.

**Architecture:** `SavedPlace` stores the directions that are on plus a hidden set for each direction. Old files decode as one-direction places. `SourceResolver` turns a place into a `ResolvedBoard` that carries checked routes for each direction. `BoardBuilder` filters arrivals by (route, direction). The editor edits the two route lists through the direction control.

**Tech Stack:** Swift 6, SwiftUI, WidgetKit, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-11-25-saved-place-both-directions-design.md`

## Global Constraints

- New places start with both directions on and every route checked in each.
- A direction is on while at least one of its routes is checked. At least one route stays checked across the place.
- Boards and widgets list soonest first, mixed, with no per-direction row split. Caps are unchanged (small 3, medium/large 4, rectangular 2, circular 1).
- Existing places must show exactly what they show today until edited.
- End stations offer only directions with departures (R23). PATH keeps its R23 exception: all routes minus hidden, because the feed labels each train's direction.
- No change to Nearby/Search/Auto station boards or the Live Activity.
- `SharedStore`: the app writes `places.json`; the widget only reads it (CLAUDE.md).
- Commands are in CLAUDE.md. Drive the Simulator with `simctl` in the background. Save build logs to `docs/build-logs/both-directions.txt`. Commit to `master` and push once after Task 3.

## Review Focus

1. A `places.json` from before the update (legacy `direction` + `hiddenRoutes`, including the v1 fixture) decodes to a one-direction place whose board equals today's. Tested in Task 1 (decode) and Task 2 (board).
2. A place with both directions on at an end station (Flatbush Av) shows only the departing direction, and its card label appears (`direction == .north`). Tested in Task 2.
3. A place whose data has an "on" direction with every route hidden drops that direction. If every on direction is empty, it falls back to all departing routes and is never blank. Tested in Task 2.
4. A PATH place with both directions on and HOB hidden only for To NJ: To NY still allows HOB (the feed may label a night Hoboken train To NY at Grove St). Tested in Task 2.
5. Encoding writes only the new keys, and a round trip is equal. Tested in Task 1.

---

### Task 1: `SavedPlace` stores directions and per-direction hidden routes

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Places/SavedPlace.swift`
- Test: `TracksideCore/Tests/TracksideCoreTests/SavedPlaceTests.swift` (create)

**Interfaces:**
- Produces:
  - `SavedPlace.directions: Set<Direction>`, `hiddenNorth: Set<String>`, `hiddenSouth: Set<String>`. The fields `direction` and `hiddenRoutes` are removed.
  - `func hidden(_ d: Direction) -> Set<String>` and `mutating func setHidden(_ routes: Set<String>, for d: Direction)`.
  - Memberwise init: `init(id: UUID = UUID(), name:, latitude:, longitude:, radiusMeters: Double = 241.4, stationID:, directions: Set<Direction> = [.north, .south], hiddenNorth: Set<String> = [], hiddenSouth: Set<String> = [])`.
  - Convenience init for a one-direction place, used by tests and conversion: `init(id: UUID = UUID(), name:, latitude:, longitude:, radiusMeters: Double = 241.4, stationID:, direction: Direction, hiddenRoutes: Set<String> = [])`. It sets `directions = [direction]` and that direction's hidden set to `hiddenRoutes`.
  - JSON keys written: `id, name, latitude, longitude, radiusMeters, stationID, directions, hiddenNorth, hiddenSouth`. Legacy keys read: `direction`, `hiddenRoutes`.

- [ ] **Step 1: Write the failing tests** in `SavedPlaceTests.swift`

```swift
@Test func legacyPlaceDecodesAsOneDirection() throws {
    let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"Home","latitude":40.8,"longitude":-73.95,"radiusMeters":241.4,"stationID":"complex-441","direction":"S","hiddenRoutes":["3"]}"#
    let p = try JSONDecoder().decode(SavedPlace.self, from: Data(json.utf8))
    #expect(p.directions == [.south])
    #expect(p.hidden(.south) == ["3"])
    #expect(p.hidden(.north).isEmpty)
}

@Test func newPlaceDefaultsToBothDirectionsAllRoutes() {
    let p = SavedPlace(name: "Work", latitude: 0, longitude: 0, stationID: "complex-611")
    #expect(p.directions == [.north, .south])
    #expect(p.hiddenNorth.isEmpty && p.hiddenSouth.isEmpty)
}

@Test func encodesOnlyNewKeysAndRoundTrips() throws {
    let p = SavedPlace(name: "Work", latitude: 1, longitude: 2, stationID: "path-GRV",
                       directions: [.north, .south], hiddenNorth: ["WTC"], hiddenSouth: ["HOB"])
    let data = try JSONEncoder().encode(p)
    let keys = Set(try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys)
    #expect(keys == ["id", "name", "latitude", "longitude", "radiusMeters", "stationID",
                     "directions", "hiddenNorth", "hiddenSouth"])
    #expect(try JSONDecoder().decode(SavedPlace.self, from: data) == p)
}

@Test func emptyDirectionsDecodeAsBoth() throws {
    let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"X","latitude":0,"longitude":0,"radiusMeters":241.4,"stationID":"complex-441","directions":[],"hiddenNorth":[],"hiddenSouth":[]}"#
    #expect(try JSONDecoder().decode(SavedPlace.self, from: Data(json.utf8)).directions == [.north, .south])
}
```
Also, the existing `TransitClientTests.decodesPinnedV1PlacesFile` must keep passing with any `.direction` assertions rewritten as `.directions == [<dir>]`.

- [ ] **Step 2: Run the tests and confirm they fail**

Run: `cd TracksideCore && swift test --filter SavedPlaceTests 2>&1 | grep -E "error:|✘|Test run"`
Expected: compile errors (`directions` has no member, extra argument).

- [ ] **Step 3: Implement it in `SavedPlace.swift`**

Write a custom `init(from:)` and `encode(to:)`. If the `directions` key is present, decode the new form; an empty set means both. Otherwise decode the legacy `direction` + `hiddenRoutes` through the convenience init's mapping. Keep `id, name, latitude, longitude, radiusMeters, stationID` required, as the synthesized decoder has them now.

- [ ] **Step 4: Fix the other compile errors, then run the whole suite**

`WidgetSourceTests` and `TransitClientTests` build places with `direction:`/`hiddenRoutes:`, which still compiles through the convenience init. Fix any reads of `place.direction` / `place.hiddenRoutes` in `SourceResolver` minimally, so the suite compiles: read `hidden(dir)` for the single direction. Task 2 replaces that code.
Run: `cd TracksideCore && swift test 2>&1 | tail -1`
Expected: `Test run with N tests … passed`.

- [ ] **Step 5: Commit**

```bash
git add TracksideCore
git commit -m "feat(core): saved places store directions and per-direction hidden routes"
```

### Task 2: Boards for places with one or both directions

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift` (`ResolvedBoard`, `SourceResolver.board(for:)`)
- Modify: `TracksideCore/Sources/TracksideCore/Board/BoardBuilder.swift` (`rows`, `upcoming`, `allRows`)
- Test: `TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift`, `BoardBuilderTests.swift`

**Interfaces:**
- Consumes: Task 1's `SavedPlace.directions`, `hidden(_:)`.
- Produces:
  - `ResolvedBoard.routesByDirection: [Direction: Set<String>]?`: checked routes for each on direction; nil means no per-direction filter (Auto boards). The init gains `routesByDirection: [Direction: Set<String>]? = nil` as the last parameter.
  - `ResolvedBoard.allowedRoutes` stays and equals the union of `routesByDirection` values for place boards (header badges, alert filter).
  - `ResolvedBoard.direction` is the single on direction, or nil when both are on.
  - `BoardBuilder.rows(snapshot:station:direction:allowedRoutes:size:now:routesByDirection: [Direction: Set<String>]? = nil, catalog:)`. When non-nil, an arrival is kept only if `routesByDirection[a.direction]?.contains(a.route) == true`. The existing filters still apply.

- [ ] **Step 1: Write the failing tests**

In `WidgetSourceTests.swift` (helpers `makeStore`, `board`, `catalog` exist):
```swift
@Test func bothDirectionPlaceShowsBothWithNoLabel() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.8, longitude: -73.95, stationID: "complex-441")
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == nil)
    #expect(b.routesByDirection == [.north: ["2", "3"], .south: ["2", "3"]])
    #expect(b.allowedRoutes == ["2", "3"])
}

@Test func perDirectionHiddenRoutesApplyOnlyToTheirDirection() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["3"], hiddenSouth: [])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection == [.north: ["2"], .south: ["2", "3"]])
}

@Test func bothDirectionPlaceAtTerminalKeepsTheDepartingOne() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Flatbush", latitude: 40.6328, longitude: -73.9475, stationID: "complex-359")
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .north)
    #expect(b.routesByDirection == [.north: ["2", "5"]])
}

@Test func onDirectionWithEveryRouteHiddenIsDropped() throws {
    let store = makeStore()
    let p = SavedPlace(name: "X", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["2", "3"], hiddenSouth: ["3"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .south)
    #expect(b.routesByDirection == [.south: ["2"]])
}

@Test func everyRouteHiddenFallsBackToAllDeparting() throws {
    let store = makeStore()
    let p = SavedPlace(name: "X", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["2", "3"], hiddenSouth: ["2", "3"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection == [.north: ["2", "3"], .south: ["2", "3"]])
}

@Test func pathBothDirectionsHidesOnlyPerDirection() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Grove", latitude: 40.7196, longitude: -74.0431, stationID: "path-GRV",
                       hiddenSouth: ["HOB"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection?[.north]?.contains("HOB") == true)
    #expect(b.routesByDirection?[.south]?.contains("HOB") == false)
}
```
Update the existing one-direction tests (`savedPlaceAtTerminalUsesTheDepartingDirection`, `pathSavedPlaceHidesOnlyHiddenRoutes`, `pathSavedPlaceKeepsTrainsTheFeedLabelsItsWay`, `savedPlaceNeverHidesEveryRouteOfItsDirection`). Each should keep its `allowedRoutes` assertion and add the matching `routesByDirection` with one key. Review Focus 1 is covered when these legacy-style places still produce today's `direction` and `allowedRoutes`.

In `BoardBuilderTests.swift`:
```swift
@Test func routesByDirectionFiltersPerDirection() {
    let s = snap([arr("2", .north, 1), arr("3", .north, 2), arr("3", .south, 3)])
    let rows = BoardBuilder.rows(snapshot: s, station: station, direction: nil, allowedRoutes: nil,
                                 size: .large, now: now, routesByDirection: [.north: ["2"], .south: ["3"]])
    #expect(rows.map(\.route) == ["2", "3"])
    #expect(rows.map(\.direction) == [.north, .south])
}
```
Use the file's existing `snap` / `arr` / `station` / `now` helpers, matching their real signatures.

- [ ] **Step 2: Run the tests and confirm they fail**

Run: `cd TracksideCore && swift test --filter "WidgetSourceTests|BoardBuilderTests|routesByDirection|bothDirection|perDirection|onDirection|everyRoute|pathBoth" 2>&1 | grep -E "error:|✘ Test|Test run"`
Expected: compile errors (no `routesByDirection`).

- [ ] **Step 3: Implement `SourceResolver.board(for:)`, `ResolvedBoard` and the `BoardBuilder` filter**

Resolver algorithm:
```
on = place.directions ∩ station.directions
if on is empty: on = station.directions, ignore hidden sets
for d in on: shown[d] = (station.mode == .path ? station.routes : station.routes(toward: d)) − place.hidden(d)
drop every d whose shown[d] is empty
if shown is empty: shown[d] = Set(station.routes(toward: d)) for d in on   // never blank
direction = shown.count == 1 ? that key : nil
allowedRoutes = union of shown values
```
`BoardBuilder`: thread `routesByDirection` through `rows → allRows → upcoming` and add the filter in `upcoming`. `tracked(...)` stays unchanged.

- [ ] **Step 4: Run the whole suite and confirm it passes**

Run: `cd TracksideCore && swift test 2>&1 | tail -1`
Expected: all tests pass, including the new ones.

- [ ] **Step 5: Commit**

```bash
git add TracksideCore
git commit -m "feat(core): place boards filter routes per direction"
```

### Task 3: Editor, cards, widgets, docs

**Files:**
- Modify: `Trackside/PlaceEditorView.swift` (`PlaceDraft`, Direction/Routes sections, `keepDirectionValid`, `routeBinding`, `isLastChecked`, `save`)
- Modify: `Trackside/StationCardView.swift` (new `routesByDirection` property passed to `BoardBuilder.rows`)
- Modify: `Trackside/SavedPlacesView.swift:14-15`, `Trackside/NearbyView.swift:27-28` (pass `board.routesByDirection`)
- Modify: `TracksideWidgets/TransitEntry.swift:42-43` (pass `board.routesByDirection`)
- Modify: `docs/superpowers/rulings.md` (append R25); create `docs/build-logs/both-directions.txt`

**Interfaces:**
- Consumes: Task 1's `SavedPlace` fields and inits, and Task 2's `ResolvedBoard.routesByDirection` and `BoardBuilder.rows(… routesByDirection:)`.
- Produces: `PlaceDraft` fields `directions: Set<Direction>`, `hiddenNorth`, `hiddenSouth`, and `viewing: Direction`, which is UI state (the list being edited) and isn't saved. `PlaceDraft.new` sets `directions = [.north, .south]`.

- [ ] **Step 1: Update the editor**

- The direction control (shown only when `station.directions.count > 1`) is bound to `draft.viewing`. With one direction, show its label as today, along with the footer "Trains only leave this station in one direction."
- The Routes list is `station.routes(toward: draft.viewing)`. A route is checked when `draft.directions.contains(viewing) && !hidden(viewing).contains(route)`.
- Checking a route in an off direction inserts that direction and sets its hidden set to that direction's other routes. Checking a route in an on direction removes it from hidden.
- Unchecking a route inserts it into hidden; if that leaves the direction with nothing checked, remove the direction. The toggle is disabled when the route is the only checked route across both directions.
- `keepDirectionValid()`:
  - When the station changes: `directions = Set(station.directions)` and both hidden sets are emptied (the station button already clears hidden).
  - When the place is opened: if `directions ∩ station.directions` is empty, set `directions = Set(station.directions)` and clear hidden.
  - `viewing` is the first on direction in `station.directions` order, or `station.directions[0]`.
- Routes footer, exact copy: `"Showing \(labels)."`, where labels are the on directions' labels joined with " and " in north, south order, e.g. "Showing Uptown and Downtown." Append " At least one route stays on." only when exactly one route is checked overall.
- `save()` writes `directions ∩ station.directions` and each hidden set `∩ station.routes`.

- [ ] **Step 2: Pass the per-direction filter through the cards and widgets**

`StationCardView`/`StationCard` get `var routesByDirection: [Direction: Set<String>]? = nil`, passed into both `BoardBuilder.rows` calls in `rows(_:now:)`. `SavedPlacesView`, `NearbyView` (the favorite card) and `TransitEntry.rows` pass `board.routesByDirection`.

- [ ] **Step 3: Build and check the references**

Run: `cd /Users/normanhoang/repos/trackside && grep -rnE "place\.direction\b|\.hiddenRoutes\b|draft\.direction\b" Trackside TracksideWidgets Shared TracksideCore/Sources`
Expected: no output, except the convenience init and legacy decode in `SavedPlace.swift`.
Run: `xcodegen generate 2>&1 | tail -15` then `xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build 2>&1 | tail -15`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Simulator check**

Install the build. Write `places.json` into the app group container (`xcrun simctl get_app_container <UDID> com.normanhoang.trackside groups`) with:
- a both-direction place at `complex-441`;
- a legacy-format place (`"direction":"S","hiddenRoutes":[]`) at `complex-359`.

Launch with `-initialTab saved -didOnboard YES`, then screenshot.
Expected:
- The 110 St card has no direction label and mixed ↑/↓ rows soonest first.
- The Flatbush card shows "Manhattan" with northbound 2/5.

Delete the seeded `places.json` afterwards. The editor needs taps, so leave its checks to Norman with exact steps.

- [ ] **Step 5: Ruling, log, commit, push**

Append to `rulings.md`:
`R25. Saved places can show both directions (Norman, 2026-11-25; docs/superpowers/specs/2026-11-25-saved-place-both-directions-design.md). A place stores the directions that are on and hidden routes per direction; new places start with both on and every route checked; boards stay soonest first, mixed. Older places load as one-direction places, unchanged until edited. Cost if wrong: a both-direction widget shows fewer trains per direction.`
Save the last 15 lines of xcodegen, xcodebuild and `swift test` to `docs/build-logs/both-directions.txt`.
```bash
git add Trackside TracksideWidgets docs/superpowers/rulings.md docs/build-logs/both-directions.txt docs/superpowers/plans/2026-11-25-saved-place-both-directions.md
git commit -m "feat(app): saved places in both directions with per-direction routes"
git push origin master
```
