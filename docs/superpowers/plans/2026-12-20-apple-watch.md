# Trackside for Apple Watch Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A watchOS app (List ⇄ Big, Places) plus a Smart Stack widget and a round complication, all showing the same trains as the phone.

**Architecture:** New logic (sync payload, watch state, Big-view row order, location choice, watch formatting) goes into `TracksideCore`, test-first on the Pi (Tasks 1–4). The watch app, the watch widget extension and the iPhone→watch WatchConnectivity sync are thin SwiftUI/WidgetKit layers built on the Mac (Tasks 5–8), following `docs/MAC_HANDOFF.md`'s evidence rules.

**Tech Stack:** Swift 5, SwiftUI, WidgetKit, WatchConnectivity, CoreLocation, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-20-apple-watch-design.md` (mockups `docs/mockups/watch-v2.png`). Rulings `docs/superpowers/rulings.md` still bind.

## Global Constraints

- watchOS deployment target 26.0. The iPhone stays iOS 26, iPhone only.
- Bundle IDs: watch app `com.normanhoang.trackside.watchkitapp`, watch widgets `com.normanhoang.trackside.watchkitapp.widgets`. Team `DZRPJF9JB6`, Automatic signing.
- The watch App Group is `group.com.normanhoang.trackside` (the same ID; each device has its own container). Don't change the phone's IDs or App Group.
- Location: When In Use only. Never Always, never a background location mode.
- US units and 12-hour clock through `USFormat` only. Never format times or distances by hand.
- Every new Codable type decodes every key with `decodeIfPresent ?? default`. Pin a v1 JSON sample in a test.
- Don't change existing `TracksideCore` behavior without a failing test first. Existing tests must stay green.
- The watch fetches feeds itself with `TransitClient`. Never route train data through the phone.
- Freshness: the watch app uses `FreshnessPolicy.state`, and the watch widgets use `FreshnessPolicy.widgetState` (R21).
- Row caps: List = `WidgetSize.medium` (4), Big crown order = `.largeWidget` (8), Smart Stack = `.rectangular` (2), circular = `.circular` (1).
- Last-known location counts only when under 300 s old (`WatchLocation.maxAge`).
- No "remind me to leave", no watch Settings, no Search, no place editing on the watch.
- Mac tasks: one task per session. Commit the last 15 lines of xcodegen/xcodebuild/swift test to `docs/build-logs/watch-taskN.txt` and Simulator screenshots, downscaled with `sips -Z 1200`, to `docs/screenshots/watch-taskN-*.png`. Run the Simulator in the background via `simctl`.

## Review Focus

1. **Rows reorder on refresh while Big is open.** The same train stays on screen, matched by route+direction+label. If it's gone, the view falls to the nearest index, never past the end → Task 2 `keepsSelectionAcrossRefresh`, `selectionGoneClamps`.
2. **"No trains" board.** `BoardBuilder` returns one row with `route == ""`. Big shows "No trains", the crown has nothing to cycle, and no direction gets remembered from it → Task 2 `noTrainsRowIsNotSelectable`.
3. **A stale or future-dated stored location.** 5:00 old exactly is too old. A timestamp slightly in the future (clock skew) counts as fresh → Task 3 `exactlyFiveMinutesIsTooOld`, `futureTimestampCounts`.
4. **An older phone build syncs to a newer watch, or a sync arrives out of order.** An unknown or missing key keeps defaults, and an older `sentAt` never overwrites newer data → Task 1 `unknownKeysIgnored`, `olderPayloadIgnored`.
5. **Remembered direction at a one-way station** (R23), where it has no rows. Start at index 0, don't crash → Task 2 `rememberedDirectionWithNoRowsStartsAtZero`.

---

### Task 1: Sync payload (phone → watch)

**Files:**
- Modify: `TracksideCore/Package.swift` (add `.watchOS(.v10)` to `platforms`)
- Create: `TracksideCore/Sources/TracksideCore/Store/WatchSyncPayload.swift`
- Modify: `TracksideCore/Sources/TracksideCore/Store/SharedStore.swift` (add `applySync`, file `watch-sync.json`)
- Test: `TracksideCore/Tests/TracksideCoreTests/WatchSyncPayloadTests.swift`

**Interfaces:**
- Produces:
  - `public struct WatchSyncPayload: Codable, Hashable, Sendable { public var places: [SavedPlace]; public var settings: AppSettings; public var sentAt: Date; public init(places:settings:sentAt:) }` with a lenient `init(from:)` (missing places → `[]`, settings → `AppSettings()`, sentAt → `.distantPast`).
  - `public static let contextKey = "payload"`
  - `public func encoded() throws -> Data` / `public static func decoded(from data: Data) -> WatchSyncPayload?` (nil on garbage). The encoder uses `.iso8601` dates, matching `SharedStore`'s encoder.
  - `SharedStore.applySync(_ p: WatchSyncPayload) -> Bool`: writes `savedPlaces` and `settings` and stores `sentAt` in `watch-sync.json`. Returns false and writes nothing when `p.sentAt <= stored sentAt`.

- [ ] **Step 1: Write failing tests** in `WatchSyncPayloadTests`:
  - `roundTrip`: a payload with 2 places and `enabledModes = [.subway]` survives `encoded()` → `decoded(from:)`, and the result is equal.
  - `emptyObjectDecodesToDefaults`: `decoded(from: Data("{}".utf8))` gives `places == []`, `settings == AppSettings()`, `sentAt == .distantPast`.
  - `unknownKeysIgnored`: `{"places":[],"futureField":1,"sentAt":"2026-12-20T22:00:00Z"}` decodes.
  - `garbageIsNil`: `decoded(from: Data("nope".utf8)) == nil`.
  - `v1SamplePinned`: a literal JSON string (one place "Home" at stationID "A15", `settings {}`, sentAt `2026-12-20T22:00:00Z`) decodes to that place name, that station and the default settings.
  - `applyWritesPlacesAndSettings`: a temp-dir `SharedStore`, then `applySync(p)` is true, and `store.savedPlaces`/`store.settings` equal p's.
  - `olderPayloadIgnored`: apply sentAt T, then T−60 → false, and the store still holds the T data. Applying the same T again also returns false.
- [ ] **Step 2:** `cd TracksideCore && swift test --filter WatchSyncPayloadTests` → FAIL (type not found).
- [ ] **Step 3:** Implement the type and `applySync` (the sentAt compare and the writes share one `lock.withLock`).
- [ ] **Step 4:** `swift test` → all pass, including the existing tests.
- [ ] **Step 5:** `git commit -m "feat(core): watch sync payload and store apply"`

### Task 2: Watch state + Big-view row order

**Files:**
- Create: `TracksideCore/Sources/TracksideCore/Watch/WatchState.swift`
- Create: `TracksideCore/Sources/TracksideCore/Watch/BigViewOrder.swift`
- Modify: `TracksideCore/Sources/TracksideCore/Store/SharedStore.swift` (property `watchState`, file `watch-state.json`)
- Test: `TracksideCore/Tests/TracksideCoreTests/WatchStateTests.swift`, `BigViewOrderTests.swift`

**Interfaces:**
- Produces:
  - `public enum WatchView: String, Codable, Sendable { case list, big }`
  - `public struct WatchState: Codable, Hashable, Sendable { public var lastView: WatchView = .list; public var directionByStation: [String: Direction] = [:]; public init() }`, lenient decode. An unknown `lastView` string becomes `.list`.
  - `SharedStore.watchState: WatchState { get set }`
  - `public struct BoardRowKey: Hashable, Sendable { route, direction, label; public init(_ row: BoardRow) }`
  - `public enum BigViewOrder`:
    - `static func selectable(_ rows: [BoardRow]) -> [BoardRow]` drops rows with `route == ""`.
    - `static func startIndex(rows: [BoardRow], tapped: BoardRowKey?, remembered: Direction?) -> Int`. Order of precedence: the tapped row's index if present, then the first row with the remembered direction, then 0.
    - `static func index(keeping key: BoardRowKey, previousIndex: Int, in rows: [BoardRow]) -> Int` finds the key's index, or else `min(previousIndex, rows.count - 1)`, floored at 0.

- [ ] **Step 1: Write failing tests:**
  - `WatchStateTests.defaults`, `emptyObjectDecodesToDefaults`, `unknownViewFallsBackToList` (`{"lastView":"grid"}` → `.list`, and other keys still decode), `storeRoundTrip` (temp-dir store, set `lastView = .big` and `directionByStation["A15"] = .south`, read back equal).
  - `BigViewOrderTests` (rows built with `BoardRow(route:direction:label:times:hasAlert:colorHex:)`; R=3 north "Uptown", 2 south "Downtown", 3 south "Downtown"):
    - `tappedWins`: tapped = key of row 2, remembered = .north → 2.
    - `rememberedDirection`: tapped nil, remembered .south → 1.
    - `nothingRemembered` → 0.
    - `rememberedDirectionWithNoRowsStartsAtZero`: all rows north, remembered .south → 0.
    - `noTrainsRowIsNotSelectable`: `selectable([BoardRow(route: "", direction: .north, label: "No trains", times: [], hasAlert: false, colorHex: nil)])` is empty.
    - `keepsSelectionAcrossRefresh`: key of "2 south" at old index 1; new rows put it at index 0 → 0.
    - `selectionGoneClamps`: key missing, previousIndex 5, 2 rows → 1. Empty rows → 0.
- [ ] **Step 2:** `swift test --filter "WatchStateTests|BigViewOrderTests"` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → all pass.
- [ ] **Step 5:** `git commit -m "feat(core): watch state and Big view row order"`

### Task 3: Which location the watch uses

**Files:**
- Create: `TracksideCore/Sources/TracksideCore/Watch/WatchLocation.swift`
- Test: `TracksideCore/Tests/TracksideCoreTests/WatchLocationTests.swift`

**Interfaces:**
- Produces:
  - `public struct ChosenLocation: Equatable, Sendable { public let location: CodableLocation; public let isLive: Bool }`. `isLive == false` drives the "near last location" label.
  - `public enum WatchLocation { public static let maxAge: TimeInterval = 300; public static func choose(live: CodableLocation?, stored: CodableLocation?, cached: CodableLocation?, now: Date) -> ChosenLocation? }`
  - Rule: if `live` is non-nil → it, `isLive: true` (any age; it's the fix that just arrived). Otherwise take the newer of `stored`/`cached` by `at`, if `now - at < maxAge` (negative age counts) → `isLive: false`. Otherwise nil.

- [ ] **Step 1: Write failing tests:** `liveWins` (live plus fresh stored → live, isLive), `newestFallback` (stored 60 s old, cached 30 s old → cached, not live), `exactlyFiveMinutesIsTooOld` (300 s → nil), `justUnderFiveMinutes` (299 s → chosen), `futureTimestampCounts` (at = now+20 → chosen), `nothing` (all nil → nil).
- [ ] **Step 2:** `swift test --filter WatchLocationTests` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → pass.
- [ ] **Step 5:** `git commit -m "feat(core): watch location choice (last fix under 5 min)"`

### Task 4: Watch text formatting

**Files:**
- Create: `TracksideCore/Sources/TracksideCore/Watch/WatchFormat.swift`
- Test: `TracksideCore/Tests/TracksideCoreTests/WatchFormatTests.swift`

**Interfaces:**
- Consumes: `USFormat.minutes/clock/shortClock`, `BoardRow`, `Freshness`.
- Produces `public enum WatchFormat`:
  - `static func bigTime(_ row: BoardRow, isRail: Bool, now: Date) -> (value: String, unit: String)` → subway/PATH `("1", "min")`. Rail `("8:51", "PM")`, split from `USFormat.clock`. Empty times → `("--", "")`.
  - `static func thenLine(_ row: BoardRow, isRail: Bool, now: Date) -> String?` → subway "then 12 · 25 min" (times 2 and 3). Rail "Track 4" when `tracks.first` is non-empty, otherwise nil. Nil when there's nothing to add.
  - `static func circular(_ row: BoardRow, isRail: Bool, freshness: Freshness, now: Date) -> String` → subway `"4m"`. Rail `USFormat.shortClock` (`"8:51"`). `"≈"` prefix when `freshness.isApproximate`. `clockOnly` subway shows `"≈" + shortClock` (R21). `.expired` or no times → `"--"`.
  - `static func locationLabel(_ c: ChosenLocation) -> String?` → `nil` when live, otherwise `"near last location"`.

- [ ] **Step 1: Write failing tests** using fixed `now` = `2026-12-20T22:00:00Z` (5:00 PM New York): `subwayBig` (time +90 s → ("1","min")), `railBig` (time 01:51Z next day → ("8:51","PM")), `thenLineSubway` (+90 s, +12 min, +25 min → "then 12 · 25 min"), `thenLineSingleTimeIsNil`, `railThenLineTrack` (track "4" → "Track 4"), `circularSubway` (+4 min live → "4m"), `circularRail` → "8:51", `circularEstimated` (→ "≈4m"), `circularClockOnly` (subway → "≈" + shortClock), `circularExpired` → "--", `labelOnlyWhenNotLive`.
- [ ] **Step 2:** `swift test --filter WatchFormatTests` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → pass. Pi checkpoint: core done; record the test count in the ledger.
- [ ] **Step 5:** `git commit -m "feat(core): watch formatting"`

---

### Task 5 (Mac): Watch targets + phone→watch sync

**Files:**
- Modify: `project.yml`. Add target `TracksideWatch` (type `application`, platform `watchOS`, sources `TracksideWatch`, deps `TracksideCore`, entitlements App Group, Info: `CFBundleDisplayName: Trackside`, `WKApplication: true`, `WKCompanionAppBundleIdentifier: com.normanhoang.trackside`, `NSLocationWhenInUseUsageDescription` copied from the phone). Embed it in `Trackside` (`- target: TracksideWatch` with `embed: true`). Add `deploymentTarget.watchOS: "26.0"`.
- Create: `Trackside/WatchSync.swift` (iPhone: `WCSession` sender), `TracksideWatch/TracksideWatchApp.swift`, `TracksideWatch/WatchSyncReceiver.swift`, `TracksideWatch/TracksideWatch.entitlements`, an app icon set.
- Modify: `Trackside/TracksideApp.swift` (call the sender on scene active and after any places/settings write).

**Interfaces:**
- Consumes: `WatchSyncPayload`, `SharedStore.applySync` (Task 1).
- Produces: `WatchSync.shared.send(store: SharedStore)` on the iPhone, which calls `updateApplicationContext([WatchSyncPayload.contextKey: payload.encoded()])` with `sentAt = Date()`, only when the session is activated and paired with the watch app installed. The watch receiver decodes the payload and calls `applySync`.

- [ ] Step 1: Add the targets. `xcodegen generate` succeeds.
- [ ] Step 2: Write the sender and receiver. Find every place the phone writes `savedPlaces` or `settings` (`grep -rn "savedPlaces =\|settings =" Trackside`) and call `send` after each one.
- [ ] Step 3: Placeholder watch screen: "N places synced" read from the watch store.
- [ ] Mac verify: `xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build` and `xcodebuild -scheme TracksideWatch -destination 'platform=watchOS Simulator,name=Apple Watch Series 11 (46mm)' build` succeed. On a paired Simulator, add a place on the phone; the watch shows "1 places synced". Screenshot `watch-task5-synced.png`.
- [ ] Commit `feat(watch): watch app target and phone→watch sync`, push `master`, stop.

### Task 6 (Mac): List ⇄ Big

**Files:**
- Create: `TracksideWatch/WatchLocationService.swift` (When In Use, one-shot fixes like `Trackside/LocationService.swift`; writes `store.updateLastKnownLocationIfNewer`), `TracksideWatch/BoardModel.swift` (resolve plus fetch plus the 45 s refresh loop while `scenePhase == .active`), `TracksideWatch/ListView.swift`, `TracksideWatch/BigView.swift`, `TracksideWatch/StationScreen.swift` (holds List/Big).
- Modify: `project.yml` to add `Shared/RouteBadge.swift` and `Shared/WidgetPalette.swift` to the watch target's sources, if they compile there (otherwise copy only the badge colors into `TracksideWatch/`).

**Interfaces:**
- Consumes: `WatchLocation.choose` (location = `ChosenLocation.location`, label via `WatchFormat.locationLabel`), `SourceResolver.resolve(.auto(mode: nil), …)`, `TransitClient.refresh`, `BoardBuilder.rows` with `.medium` (List) / `.largeWidget` (Big), `BigViewOrder`, `WatchFormat.bigTime/thenLine`, `SharedStore.watchState`, `FreshnessPolicy.state`, `USFormat`.
- Produces: `StationScreen(source: WidgetSource)`. Task 7 reuses it with `.savedPlace(id)`.

- [ ] Behavior to implement, per the spec's "List" and "Big" sections:
  - Opens on `watchState.lastView`.
  - Tapping a non-row area toggles the view and saves `lastView`.
  - Tapping a row opens Big at `startIndex(tapped:)` and saves that row's direction for the station.
  - The Digital Crown (`digitalCrownRotation` stepping through `selectable` rows) changes the row and saves the direction when the crown stops.
  - On refresh, `index(keeping:)` keeps the selected row.
  - States: vacation and `needsSetup` use the phone's wording. With no location → "Locating…" plus a "Places" button. With no permission → a sentence asking him to allow location in Settings.
- [ ] Mac verify: both schemes build. `xcrun simctl location <watch-udid> set 40.8041,-73.9665` (110 St). Screenshots: `watch-task6-list.png`, `watch-task6-big.png`, `watch-task6-no-location.png`. Let Norman do the taps if `simctl` can't, and say so in the build log.
- [ ] Commit `feat(watch): List and Big views`, push, stop.

### Task 7 (Mac): Places page

**Files:**
- Create: `TracksideWatch/PlacesView.swift`
- Modify: `TracksideWatch/TracksideWatchApp.swift` (horizontal `TabView` with `.page`: Nearby `StationScreen(.auto(mode: nil))`, then Places)

**Interfaces:**
- Consumes: `store.savedPlaces`, `StationScreen(source: .savedPlace(id))`, `BoardBuilder.rows(... size: .circular)` for each card's one row.

- [ ] Cards show icon (if `settings.showPlaceIcons`), "name · station", and one row. Rail rows use `USFormat.railTime`. Empty list → "Add places in Trackside on your iPhone." Tap → `NavigationLink` to `StationScreen`. Back returns to Places, and the Nearby page is unchanged.
- [ ] Mac verify: build. With 3 places synced, screenshots `watch-task7-places.png` and `watch-task7-place-open.png`.
- [ ] Commit `feat(watch): saved places page`, push, stop.

### Task 8 (Mac): Watch-face widgets + device checklist

**Files:**
- Create: `Shared/WidgetLoader.swift`. Move the body of `TracksideWidgets/TransitProvider.swift` `load(source:recordAutoShown:log:)` here, unchanged. Wrap the `LiveActivityController.update` call in `#if os(iOS)`, and take the store and location as parameters instead of `WidgetStore.shared`/`currentLocation()`.
- Modify: `TracksideWidgets/TransitProvider.swift` to call `WidgetLoader.load`. The phone's widget behavior must not change.
- Create: target `TracksideWatchWidgets` (watchOS `app-extension`, embedded in `TracksideWatch`, `NSWidgetWantsLocation: true`, App Group), `TracksideWatchWidgets/WatchWidgets.swift` (`StaticConfiguration`, families `.accessoryRectangular` and `.accessoryCircular`, source `.auto(mode: nil)`, `recordAutoShown: false`).
- Create: `docs/reviews/watch-device-check.md`.

**Interfaces:**
- Consumes: `WidgetLoader.load`, `WatchFormat.circular`, `FreshnessPolicy.widgetState`, `BoardBuilder.rows` with `.rectangular`/`.circular`.

- [ ] Watch widget location: `WatchLocation.choose(live: nil, stored: store.lastKnownLocation, cached: CLLocationManager().location, now:)?.location`, passed to `WidgetLoader.load`. This is the same 5-min rule as the app. The phone provider keeps passing its own `currentLocation()`, unchanged.
- [ ] Rectangular: station name + distance, 2 rows. Circular: badge + `WatchFormat.circular`. Tapping either opens the app.
- [ ] Mac verify: phone widgets still build and look the same (`task11-home-live.png` layout). Watch widgets build. Screenshot of the rectangular widget in the Smart Stack gallery: `watch-task8-stack.png`.
- [ ] Write `docs/reviews/watch-device-check.md` as a numbered ✅/❌ list:
  1. The watch app installs with the iPhone app.
  2. A place added on the phone appears on the watch within 1 min with the phone app open.
  3. With the phone in airplane mode and the watch on Wi-Fi/cellular, times still load.
  4. First wrist raise mid-walk shows "near last location", then switches.
  5. Tap a row → Big on that train; the crown cycles; reopening starts on that direction.
  6. The Smart Stack/complication age seen over 1 hr of normal wear (note the oldest).
  7. Rail station shows clock + track in List/Big and "8:51" on the complication.
- [ ] Commit `feat(watch): Smart Stack widget and complication`, push, stop. The task stays open until Norman reports back on the checklist.
