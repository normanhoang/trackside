# LIRR + Metro-North Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** LIRR and Metro-North departures (clock time + track) everywhere subway and PATH work, with Systems and "Auto widgets include" settings.

**Architecture:** Two new `Mode` cases share one `RailFeedParser` over the MTA railroad GTFS-realtime feeds (track/status from MTA extension field 1005). Station lists are generated from MTA static GTFS by a Python script. Settings gain `enabledModes` and `autoModes`; `SourceResolver`, `StationCatalog` and `BoardBuilder` take them into account. The app, widgets and Live Activity render railroad rows as one train per row.

**Tech Stack:** Swift 6 toolchain, Swift Testing, SwiftProtobuf, SwiftUI/WidgetKit/ActivityKit/AppIntents, XcodeGen, Python 3 stdlib.

**Spec:** `docs/superpowers/specs/2026-11-21-railroads-design.md` (approved 2026-11-21). Base spec and rulings still apply: `docs/superpowers/specs/2026-11-19-nyc-transit-widget-design.md`, `docs/superpowers/rulings.md`.

## Global Constraints

- TransitCore: pure Foundation + SwiftProtobuf; tests use saved fixtures, never the network; core behavior changes start from a failing test.
- Existing JSON (settings, places, snapshots) must keep decoding: every new key is optional with the spec's default. `Mode` raw values `subway`, `path` unchanged; new raw values `lirr`, `mnr`.
- Existing widget configurations keep working (`auto`, `auto-subway`, `auto-path`, `place.*`, `station.*` IDs unchanged).
- Feeds (no key): LIRR `https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/lirr%2Fgtfs-lirr`, Metro-North `…/mtagtfsfeeds/mnr%2Fgtfs-mnr`, alerts `…/camsys%2Flirr-alerts.json`, `…/camsys%2Fmnr-alerts.json`. Static: `https://rrgtfsfeeds.s3.amazonaws.com/gtfslirr.zip`, `…/gtfsmnr.zip`.
- Railroad row text: `8:51 PM · Trk 4`, or `8:51 PM` with no track. Ignores the Time format and Train label settings. 12-hour clock via `USFormat`, never by hand.
- Direction labels for railroad stations: `.north` = "To the city", `.south` = "From the city".
- Defaults: Systems all four on; Auto include Subway + PATH on, LIRR + Metro-North off.
- Caps unchanged: small 3, medium/large 4, rectangular 2, circular 1, Live Activity 1 + 2.
- Location rules unchanged (When In Use + `NSWidgetWantsLocation`). One task per session; each task saves the last 15 lines of each verify command to `docs/build-logs/railN.txt`, commits, pushes `feat/v1` (CLAUDE.md).
- Every task leaves `xcodebuild -scheme NYCTransit -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build` green, not just `swift test`.

## Review Focus

1. **Stop-ID collisions between railroads.** LIRR stop `"1"` is Albertson; Metro-North stop `"1"` is Grand Central. Last-stop names and station lookups must match within the same mode. → Task R1 test `railLastStopNamesStayWithinMode`.
2. **LIRR route `"1"` vs subway route `"1"`.** Railroad arrivals must carry branch codes, never raw GTFS route IDs, or badges/colors/filters/alerts mix. → Task R1 test `lirrArrivalsUseBranchCodes`, Task R1 test `railAlertsMapToBranchCodes`.
3. **A trip with an empty route_id** (one exists in the LIRR fixture) or an unknown route ID must be skipped, not crash or show a blank badge. → Task R1 test `lirrSkipsTripsWithUnknownRoute`.
4. **Auto with no systems left** (only LIRR on in Systems, LIRR off in Auto include) must still resolve to LIRR, not `.needsSetup`. → Task R2 test `effectiveAutoFallsBackToEnabledSystems`.
5. **Nearby refreshing 8 railroad stations** must not download the same 130 KB feed 8 times. → Task R1 test `railRefreshSharesOneDownload`.

---

## File Structure

```
scripts/build_rail_stations.py                       # static GTFS zip -> lirr/mnr station JSON (R1)
TransitCore/Sources/TransitCore/
  Models.swift                                       # Mode cases, Arrival.track (R1)
  Feeds/RailLines.swift                              # route_id -> branch code + color (R1)
  Feeds/RailFeedParser.swift                         # GTFS-rt + ext 1005 -> [Arrival] (R1)
  Feeds/FeedRouter.swift                             # railFeed / railAlerts URLs (R1)
  Feeds/FeedCache.swift                              # short-lived shared downloads (R1)
  Feeds/TransitClient.swift                          # rail snapshot (R1)
  AlertsParser.swift                                 # routeMap parameter (R1)
  StationCatalog.swift                               # loads rail JSON, modes-set overloads (R1/R2)
  Resources/lirr_stations.json  mnr_stations.json    # generated (R1)
  Store/AppSettings.swift                            # enabledModes, autoModes (R2)
  Places/WidgetSource.swift                          # .systemOff, auto modes (R2)
  Board/BoardBuilder.swift                           # rail rows, tracks, tracked() (R2)
  Formatting.swift                                   # USFormat.railTime (R2)
TransitCore/Tests/TransitCoreTests/
  Fixtures/lirr_gtfs.pb mnr_gtfs.pb lirr_alerts.json mnr_alerts.json   # captured 2026-11-21T18:08:27Z (already in the working tree)
  RailTests.swift                                    # R1
  (existing test files extended in R2)
NYCTransit/  SettingsView, NearbyView, SearchView, PlaceEditorView, StationCardView (R3)
Shared/      RouteBadge (pill), TrainActivityAttributes, LiveActivityController, TrackIntent (R3/R4)
NYCTransitWidgets/  TransitEntry, TransitProvider, TransitWidget, Views/*, TrainLiveActivity, ConfigIntent (R2 minimal, R4)
```

---

### Task R1: Railroad data in the core (modes, stations, parser, client)

**Files:**
- Create: `scripts/build_rail_stations.py`, `TransitCore/Sources/TransitCore/Resources/lirr_stations.json`, `mnr_stations.json`, `Feeds/RailLines.swift`, `Feeds/RailFeedParser.swift`, `Feeds/FeedCache.swift`, `TransitCore/Tests/TransitCoreTests/RailTests.swift`
- Modify: `Models.swift`, `Feeds/FeedRouter.swift`, `Feeds/TransitClient.swift`, `AlertsParser.swift`, `StationCatalog.swift`, `Fixtures/CAPTURED.txt` (already has the four new lines)
- App compile fixes only: `NYCTransit/PlaceEditorView.swift:142` (mode name), any other exhaustive `Mode` switch

**Interfaces — Produces:**
```swift
public enum Mode: String, Codable, Sendable, CaseIterable { case subway, path, lirr, mnr
    public var isRail: Bool { get }          // lirr, mnr
    public var displayName: String { get }   // "MTA Subway", "PATH", "LIRR", "Metro-North"
}
// Arrival gains `public let track: String?` (init param `track: String? = nil`, last; decodeIfPresent)
public enum RailLines {
    public static func line(mode: Mode, routeID: String) -> (code: String, colorHex: String)?
}
public enum RailFeedParser {
    public static func arrivals(from data: Data, mode: Mode, stopIDs: Set<String>, now: Date) throws -> [Arrival]
}
extension FeedRouter {
    public static func railFeed(for mode: Mode) -> URL?      // nil for subway/path
    public static func railAlerts(for mode: Mode) -> URL?
}
// AlertsParser.activeUnplanned(from:now:routeMap: [String: String] = [:]) — when routeMap is non-empty,
// informed route_ids are mapped through it and unmapped ones dropped.
```

`RailLines` table (code, colorHex from routes.txt):
- LIRR: 1 BAB `#00985F`, 2 HEM `#CE8E00`, 3 OB `#00AF3F`, 4 RON `#A626AA`, 5 MTK `#00B2A9`, 6 LB `#FF6319`, 7 FR `#6E3219`, 8 WH `#00A1DE`, 9 PW `#C60C30`, 10 PJ `#006EC7`, 11 BP `#60269E`, 12 CTZ `#4D5357`, 13 GP `#A626AA`
- Metro-North: 1 HUD `#009B3A`, 2 HAR `#0039A6`, 3 NH `#EE0034`, 4 NC `#EE0034`, 5 DAN `#EE0034`, 6 WAT `#EE0034`

Parser rules (spec "Rows"): time = departure ?? arrival; keep only `time > now`; drop stops whose ext-1005 status is `"Departed"`; drop the trip's own last stop (trips ending here); `route` = branch code, `colorHex` = line color, `headsign` = `""`, `stopID` = the GTFS stop_id, `lastStopID` = last stop_time_update's stop_id, `track` = ext-1005 track (nil when empty/absent); direction: LIRR `direction_id == 1` → `.north`, else `.south`; Metro-North → `.north` iff last stop_id == `"1"` (Grand Central). Skip trips whose route has no `RailLines` entry. How to read field 1005 (vendored extension proto vs `unknownFields`) is the builder's call.

Station JSON (script): one `Station` per static stop that at least one trip serves. `id` = `"lirr-<stop_id>"` / `"mnr-<stop_id>"`, `name` = stop_name, `mode`, `stopIDs` = `[stop_id]`, `routes` = sorted branch codes of routes serving it (stop_times ⨝ trips), lat/lon, `northLabel` "To the city", `southLabel` "From the city", `stopLabels` `{}`. Same CLI shape as `build_stations.py` (`--zip PATH`, default download; `--out`).

`FeedCache`: an actor inside `TransitClient` that shares one download per URL for 20 s (coalescing in-flight requests). Used for railroad feeds and railroad alerts.

`TransitClient.refresh` for a rail station: fetch `railFeed(for:)` via the cache, parse with the station's `stopIDs`, alerts best-effort from `railAlerts(for:)` with `routeMap` = that railroad's route_id → code, filtered to the station's routes. A successful decode with zero departures is saved (like subway, R10); a failure returns the stored snapshot.

Fixture time constant in tests: `2026-11-21T18:08:27Z`.

- [ ] **Step 1: Write the failing tests in `RailTests.swift`**

```swift
@Test func lirrPennDepartures()          // stopIDs ["237"], mode .lirr: 14 arrivals; first = route "RON", time 18:19:00Z,
                                         // track "19", direction .south; its lastStopID names "Ronkonkoma" among .lirr stations
@Test func lirrJamaicaBothDirections()   // ["102"]: 55 arrivals; first four (time, route, track, direction):
                                         // 18:11:13Z RON "8" .south; 18:13:33Z RON "1" .north; 18:14:49Z WH "7" .south; 18:15:00Z CTZ "12" .north
@Test func lirrArrivalsUseBranchCodes()  // every route at Jamaica ∈ RailLines LIRR codes; none is "1"..."13"; colorHex non-nil
@Test func lirrSkipsTripsWithUnknownRoute() // parsing all LIRR stopIDs from the catalog never yields route "" and doesn't throw
@Test func terminalShowsNoArrivingTrains()  // Penn ["237"]: no arrival has lastStopID "237"; MNR GCT ["1"]: none has lastStopID "1"
@Test func mnrGrandCentralDepartures()   // mode .mnr ["1"]: 67 arrivals; first = HAR, 18:14:00Z, track "106", .south, last-stop name "Southeast"
@Test func mnrDirectionFromGrandCentral()// ["124"] Stamford: first = NH 18:22:00Z track "5" .north (ends at GCT); second NH 18:26:00Z track "2" .south
@Test func mnrDropsDepartedStops()       // ["131"]: no arrival with tripID "3272099" (status "Departed" with a future time)
@Test func railLastStopNamesStayWithinMode() // catalog.station(id: "lirr-1")?.name == "Albertson", "mnr-1" == "Grand Central";
                                         // MNR arrival lastStopID "1" resolves to "Grand Central" when looked up within .mnr
@Test func railCatalogStations()         // "lirr-237" name "Penn Station" mode .lirr; "lirr-102" routes ⊇ ["BAB","RON","WH"];
                                         // "mnr-1" routes ⊇ ["HUD","HAR","NH"], northLabel "To the city"; no rail station has empty routes
@Test func railAlertsMapToBranchCodes()  // lirr_alerts.json with LIRR routeMap: every alert's routes ⊆ LIRR codes (raw "12" → "CTZ")
@Test func arrivalWithoutTrackDecodes()  // Arrival JSON without "track" decodes with track nil
@Test func railRefreshSharesOneDownload()// FakeFetcher serving lirr_gtfs.pb + lirr_alerts.json; refresh lirr-237 and lirr-102 concurrently
                                         // → LIRR feed URL requested exactly once; both snapshots saved with non-empty arrivals
@Test func railRefreshFailureKeepsSnapshot() // failing fetcher → returns stored snapshot unchanged
```
Plus extend `FeedRouterTests`: `railFeed(for: .lirr)` / `.mnr` equal the spec URLs, `.subway` → nil.

- [ ] **Step 2:** `cd TransitCore && swift test` → FAIL (types missing). Keep the RED output for the report.
- [ ] **Step 3:** Write `scripts/build_rail_stations.py`, run it for both zips, commit the JSON. `StationCatalog.bundled` loads `lirr_stations` and `mnr_stations` too.
- [ ] **Step 4:** Implement the interfaces above. In `BoardBuilder.rowLabel`, the last-stop lookup must search stations of the arrival's own mode (it is `.subway`-only today); rail labeling proper is R2.
- [ ] **Step 5:** `swift test` → all pass (102 existing + new). `xcodegen generate && xcodebuild … build` → `** BUILD SUCCEEDED **`.
- [ ] **Step 6:** Logs to `docs/build-logs/rail1.txt`; commit `feat(core): LIRR and Metro-North feeds, stations, parser`; push.

### Task R2: Settings, Auto resolution and railroad rows in the core

**Files:**
- Modify: `Store/AppSettings.swift`, `Places/WidgetSource.swift`, `StationCatalog.swift`, `Board/BoardBuilder.swift`, `Formatting.swift`; tests in `AppSettingsTests`, `WidgetSourceTests`, `BoardBuilderTests`, `FormattingTests`, `StationCatalogTests`
- Compile-only: `NYCTransitWidgets/TransitEntry.swift:15`, `TransitProvider.swift:59` (handle `.systemOff`: no board, message "Turn on <displayName> in Settings")

**Interfaces — Consumes:** R1 `Mode`, `Arrival.track`. **Produces:**
```swift
// AppSettings
public var enabledModes: Set<Mode> = Set(Mode.allCases)   // decode: empty or missing → all
public var autoModes: Set<Mode> = [.subway, .path]        // stored as chosen; may include disabled modes
public var effectiveAutoModes: Set<Mode> { get }          // autoModes ∩ enabledModes, or enabledModes when that is empty
// Resolution gains: case systemOff(Mode)
// StationCatalog
public func nearest(latitude: Double, longitude: Double, modes: Set<Mode>, limit: Int) -> [(station: Station, meters: Double)]
public func search(_ query: String, limit: Int, modes: Set<Mode>) -> [Station]
// BoardRow gains `public let tracks: [String?]` (init param `tracks: [String?] = []`, parallel to times)
public static func tracked(route: String, direction: Direction, label: String, snapshot: StationSnapshot,
                           station: Station, now: Date, trainLabel: TrainLabel,
                           catalog: StationCatalog = .bundled) -> BoardRow?   // ≤ 3 times (+ tracks) of that train line; nil if none upcoming
// USFormat
public static func railTime(_ time: Date, track: String?) -> String   // "8:51 PM · Trk 4" / "8:51 PM"
public static func shortClock(_ time: Date) -> String                 // "8:51" (circular widget), America/New_York
```

Rules:
- `SourceResolver.resolve(.auto(mode: m), …)`: if `m` is set and not in `settings.enabledModes` → `.systemOff(m)`. Allowed set = `[m]` or `settings.effectiveAutoModes`. Saved places win when contained and their station's mode ∈ `enabledModes` (and == `m` when set). Vacation measures nearest among the allowed set. Nearest among the allowed set. Last-used-place fallback uses the saved-place filter. `.savedPlace` / `.station` sources ignore `enabledModes`.
- `BoardBuilder.rows` for a rail station: one row per upcoming arrival (filters for direction/routes/time as today), `label` = last stop's name looked up within the station's mode (fallback: direction label), `times` = `[time]`, `tracks` = `[track]`, `hasAlert`/`colorHex` as today, capped by size, ignoring the `label:` parameter. Subway/PATH rows unchanged; their `tracks` = `[]`.
- `tracked(...)`: subway/PATH = the existing grouped row for (route, direction) with that label (first row if no label matches); rail = arrivals with the same route, direction and last-stop label, up to 3, with tracks.

- [ ] **Step 1: Write failing tests**
```swift
// AppSettingsTests
@Test func railSettingsDefaults()        // enabledModes == all 4; autoModes == [.subway,.path]; old settings JSON without the keys decodes to these
@Test func emptyEnabledModesDecodesToAll()
@Test func effectiveAutoFallsBackToEnabledSystems() // enabled [.lirr], auto [.subway,.path] → effective [.lirr]
@Test func greyedAutoModeKeepsValue()    // enabled [.subway], auto [.subway,.lirr] → effective [.subway]; autoModes still contains .lirr
// WidgetSourceTests (location = Penn Station LIRR 40.75058844,-73.99358408)
@Test func autoIgnoresRailByDefault()    // default settings → nearest board station.mode == .subway
@Test func autoIncludesRailWhenOn()      // autoModes ⊇ [.lirr] → board station id "lirr-237"
@Test func autoSubwayWithSubwayOffIsSystemOff() // enabled [.path,.lirr,.mnr], .auto(mode:.subway) → .systemOff(.subway)
@Test func savedRailPlaceWinsWithRailOutOfAuto() // place at Jamaica pinned to lirr-102, location at it, default autoModes → board station "lirr-102"
@Test func savedPlaceOfDisabledSystemDoesNotWinAuto() // same with .lirr not enabled → nearest subway station instead
@Test func fixedStationIgnoresSystems()  // .station(id:"lirr-102") with .lirr disabled → .board
@Test func vacationUsesAutoSystems()     // location at Stamford (41.046611,-73.542846), vacationMode on: default → .vacation; autoModes ⊇ [.mnr] → board "mnr-124"
// BoardBuilderTests (snapshot from RailFeedParser fixtures, now = fixture time)
@Test func railRowsOneTrainPerRow()      // Jamaica .medium: 4 rows; labels ["Ronkonkoma","Penn Station","West Hempstead","Atlantic Terminal"]; each times.count == 1; tracks [["8"],["1"],["7"],["12"]]
@Test func railRowsIgnoreTrainLabelSetting() // same with label: .direction → identical rows
@Test func railRowsFilterDirection()     // Jamaica direction .north: every row direction .north
@Test func trackedRailLine()             // tracked(route:"RON", direction:.south, label:"Ronkonkoma", Jamaica) → ≤3 times, all RON to Ronkonkoma, ascending, tracks.count == times.count
@Test func trackedSubwayUnchanged()      // tracked for 110 St 2 downtown == the grouped row BoardBuilder.rows returns for it
// FormattingTests
@Test func railTimeWithTrack()           // 2026-11-21T18:19:00Z, "19" → "1:19 PM · Trk 19"; nil → "1:19 PM"; "" → "1:19 PM"
@Test func shortClockNoSuffix()          // 2026-11-21T18:19:00Z → "1:19"
// StationCatalogTests
@Test func nearestWithModesSet()         // Penn LIRR location, modes [.subway] → first is a subway station; [.lirr] → "lirr-237"
@Test func searchWithModesSet()          // "Penn" modes [.subway,.path] → no rail station; modes all → contains "lirr-237"
```
- [ ] **Step 2:** `swift test` → FAIL. Keep RED output.
- [ ] **Step 3:** Implement. Update the existing tests that encode the old Auto rules only if they break (they should not: defaults keep subway + PATH).
- [ ] **Step 4:** `swift test` → all pass. `xcodebuild … build` → succeeded (with the `.systemOff` compile fix).
- [ ] **Step 5:** Logs to `docs/build-logs/rail2.txt`; commit `feat(core): systems settings, rail auto resolution and rows`; push.

### Task R3: App — badges, Settings, Nearby/Search, place editor

**Files:** Modify `Shared/RouteBadge.swift`, `NYCTransit/SettingsView.swift`, `NearbyView.swift`, `SearchView.swift`, `PlaceEditorView.swift`, `StationCardView.swift`, `NYCTransitWidgets/ConfigIntent.swift`

**Interfaces — Consumes:** R1 `Mode.displayName`, `Mode.isRail`; R2 `enabledModes`, `autoModes`, `effectiveAutoModes`, `nearest(…modes:)`, `search(…modes:)`, `BoardRow.tracks`, `USFormat.railTime`.

- [ ] **RouteBadge:** codes longer than 1 character (`BAB`, `HUD`, PATH targets) render as a capsule sized to the text; single characters stay circles. Color = `colorHex` when given.
- [ ] **Settings:** first sections (above "Train label", so a launch screenshot shows them) **Systems** (four toggles in `Mode.allCases` order, labels `displayName`; the last enabled toggle is disabled) and **Auto widgets include** (four toggles bound to `autoModes`; a toggle is disabled when its mode is not in `enabledModes`). Footer: "Auto widgets near Penn Station or Grand Central keep showing the subway unless LIRR / Metro-North are on here." When `autoModes ∩ enabledModes` is empty, add: "Nothing selected here is turned on, so Auto uses every system that's on." Saving reloads widget timelines (existing `AppModel.settings` didSet).
- [ ] **Nearby filter and Search:** a filter whose "All" means `effectiveAutoModes` and whose other choices are each mode in `enabledModes` (order of `Mode.allCases`). ≤ 2 choices besides All → segmented `Picker`; more → `Menu` labeled with the current choice ("All ▾"). Nearby passes the chosen set to `nearest(…modes:limit: 8)` and to the favorite resolution; Search adds the same filter and uses `search(…modes:)`. A filter choice whose mode gets turned off resets to All.
- [ ] **Station card rows:** for rail stations, `BoardRowView` shows `USFormat.railTime(times[0], track: tracks.first ?? nil)` (expired → `--`, estimated → `≈` + 0.5 opacity as today). Header badges for rail stations = their route codes (today only subway shows badges).
- [ ] **Place editor:** mode label uses `displayName` (`PlaceEditorView.swift:142`); direction picker uses the station's north/south labels (already "To the city"/"From the city" from data); the route checklist works with branch codes.
- [ ] **Edit Widget station search** (`ConfigIntent.swift` `entities(matching:)`): only stations whose mode ∈ `SharedStore` settings `enabledModes`.
- [ ] **Mac verify (Simulator, background per CLAUDE.md):** `simctl location set` to `40.75058844,-73.99358408`; launch → Nearby shows only subway/PATH stations under All; screenshot. Launch with `-initialTab settings` → screenshot of the Systems and Auto include sections. Launch with a new DEBUG argument `-nearbyFilter lirr` (next to `-initialTab`) → a Penn Station card with rows in the `RON Ronkonkoma 1:19 PM · Trk 19` style (live times differ); screenshot. Save to `docs/screenshots/rail3-*.png`. Logs to `docs/build-logs/rail3.txt` (xcodegen, xcodebuild, swift test).
- [ ] **Commit** `feat(ios): LIRR and Metro-North in the app`; push.

### Task R4: Widgets and Live Activity for railroads

**Files:** Modify `NYCTransitWidgets/TransitWidget.swift`, `Views/{Small,Medium,Rectangular,Circular}View.swift`, `TransitEntry.swift`, `TrainLiveActivity.swift`, `Shared/TrainActivityAttributes.swift`, `Shared/LiveActivityController.swift`, `Shared/TrackIntent.swift`

**Interfaces — Consumes:** R2 `BoardBuilder.tracked`, `BoardRow.tracks`, `USFormat.railTime`, `.systemOff`. **Produces:** `TrainActivityAttributes.ContentState` gains `var tracks: [String?]` (decode missing as `[]`); attributes gain `let isRail: Bool`.

- [ ] **Widget rows:** a rail row = badge, ⚠︎ rule as today, last-stop label, `railTime` text (expired `--`, estimated `≈` + dim). Circular: badge + `USFormat.shortClock(time)`. Rectangular: 2 rows. Small: label may truncate before the time.
- [ ] **`.systemOff(mode)`** renders "Turn on \(mode.displayName) in Settings" in `MessageView`.
- [ ] **TrackIntent and LiveActivityController.update** use `BoardBuilder.tracked(...)` instead of their own row matching; `start` stores `tracks`.
- [ ] **Live Activity, rail:** big text `railTime(times[0], track:)`; second line "then 9:03 PM, 9:33 PM · <label>"; station name and "as of" as today; stale → `--`. Dynamic Island compact trailing = clock time. Subway layout unchanged.
- [ ] **Mac verify:** Simulator build; device build + install per CLAUDE.md Commands. Leave on-device checks to Norman with this list: Auto widget near Penn shows subway by default; turning LIRR on in Auto include switches it; a widget set to station Jamaica (LIRR) shows `RON Ronkonkoma 1:19 PM · Trk 8`-style rows; "Track this" on a rail row shows clock time + track on the lock screen. Logs to `docs/build-logs/rail4.txt`.
- [ ] **Commit** `feat(widgets): LIRR and Metro-North widgets and Live Activity`; push.

---

## Self-review notes

- **Spec coverage:** goals 1 → R1–R4; 2 (Systems, explicit picks keep working) → R2 resolver + R3 UI + R4 systemOff; 3 (Auto include, effective set, greyed keep value) → R2 + R3; 4 (clock + track) → R2 `railTime` + R3/R4 rendering. Rows (one train, last-stop label, branch badge, departures only, Departed dropped, direction) → R1 parser + R2 builder. Alerts → R1. Nearby/Search hidden unless asked → R3. Vacation → R2. Live Activity → R4.
- **Fixture facts** were computed from the captured feeds at `2026-11-21T18:08:27Z` with the parser rules above (Penn 14, Jamaica 55, GCT 67 departures). If an implementer's parser disagrees, re-check the rules before changing the numbers.
