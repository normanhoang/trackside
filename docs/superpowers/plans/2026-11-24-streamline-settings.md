# Streamline Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove six Settings options and the 📌 widget source, keeping today's default behavior, with no references left in code or the living docs.

**Architecture:** Delete the setting fields, enums and `WidgetSource.station` from TracksideCore (test-first), then fix every call site in the app, widget and shared targets, then update the docs. Old settings files and old 📌 widgets load as defaults / Auto.

**Tech Stack:** Swift 6, SwiftUI, WidgetKit, App Intents, Swift Testing, XcodeGen.

**Spec:** `docs/superpowers/specs/2026-11-24-streamline-settings-design.md`

## Global Constraints

- Kept defaults: Direction labels; one card for both directions; minutes `"4m"`; relative `"Updated 2m ago"` (widget: `"2m ago"`); tap on station opens Apple Maps walking directions; tabs Nearby, Saved, Search in that order.
- Search empty-state text, exact: `"Search any station by name."`
- Settings toggle label, exact: `"Show ➤ / ♥ in widgets"`.
- Saved places, remaining settings and placed widgets must not reset. Old settings JSON with removed keys loads cleanly; old 📌 widgets show Auto, never "Open app to set up".
- Rail clock times + tracks and R21 widget windows (`.clockOnly` → `shortClock`, 30+ min `--`) unchanged.
- Untouched Settings rows: Systems, Auto widgets include, App color, Widget color, Favorites first within, Show ➤ / ♥, Vacation mode, Show service alerts, Saved places order, Widget activity.
- US formatting through `USFormat` only. Don't touch dated specs, plans, reviews, build logs or `docs/mockups/`.
- Commands from CLAUDE.md; Simulator driven by `simctl` in the background only.
- Commits land on `master` locally; push once after Task 3 (Task 1 alone leaves the Xcode targets uncompilable).

## Review Focus

1. Settings file holding every removed key (`"trainLabel":"lastStop"`, `"timeFormat":"clock"`, `"tabs":["search"]`, …) plus a kept value → kept value survives, no throw. Test in Task 1.
2. Widget configured before the update with a `station.<id>.<dir>` entity ID → `SourceEntity.from` returns nil, provider uses `.auto`; icon `➤`. Checked by build + code read in Task 2 (no widget test target).
3. Subway rows at a station whose `stopLabels` differ per platform (Times Sq 7: "Queens"/"Hudson Yards") still use those labels after the `TrainLabel` parameter is gone. Existing test `timesSquareSevenTrainLabels` must stay green in Task 1.
4. Rail rows keep last-stop labels within their own mode (Grand Central not Albertson) after `.lastStop` is removed from the public API. Existing `railLastStopNamesStayWithinMode` kept (minus the `label:` argument) in Task 1.
5. Circular widget: subway shows the number plus `"min"` (e.g. `"4"` / `min`); rail shows `shortClock`. Code read + Simulator in Task 2.

---

### Task 1: Remove the options from TracksideCore

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Store/AppSettings.swift`
- Modify: `TracksideCore/Sources/TracksideCore/Board/BoardBuilder.swift:42-145`
- Modify: `TracksideCore/Sources/TracksideCore/Formatting.swift:50-70`
- Modify: `TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift:3-45`
- Test: `TracksideCore/Tests/TracksideCoreTests/{AppSettingsTests,FormattingTests,BoardBuilderTests,RailTests,WidgetSourceTests}.swift`

**Interfaces:**
- Produces (later tasks call these exactly):
  - `AppSettings` without `trainLabel`, `stationDisplay`, `timeFormat`, `updatedFormat`, `openMapsOnTap`, `preferGoogleMaps`, `tabs`. Enums `TrainLabel`, `StationDisplay`, `TimeFormat`, `UpdatedFormat`, `AppTab` deleted.
  - `BoardBuilder.rows(snapshot:station:direction:allowedRoutes:size:now:catalog:)` (no `label:`)
  - `BoardBuilder.tracked(route:direction:label:snapshot:station:now:catalog:)` (no `trainLabel:`; `label` here is the row label string, kept)
  - `USFormat.trainTime(_ time: Date, now: Date) -> String` → `"4m"`
  - `USFormat.updated(fetchedAt: Date, now: Date) -> String` → `"now"` / `"2m ago"` / `"2h ago"`
  - `WidgetSource` cases: `.auto(mode: Mode?)`, `.savedPlace(UUID)` only.

- [ ] **Step 1: Write the migration test and rewrite tests for removed options**

In `AppSettingsTests.swift` add:
```swift
@Test func removedKeysAreIgnored() throws {
    let json = #"{"trainLabel":"lastStop","stationDisplay":"separate","timeFormat":"clock","updatedFormat":"exact","openMapsOnTap":false,"preferGoogleMaps":true,"tabs":["search"],"widgetColorID":"pink"}"#
    var expected = AppSettings()
    expected.widgetColorID = "pink"
    #expect(try decode(json) == expected)
}
```
Then: drop the removed fields' lines from `defaults`; `partialObjectKeepsOtherDefaults` uses `{"widgetColorID":"pink"}`; `unknownEnumValueFallsBackToFieldDefault` uses `{"appColor":"bogus","widgetColorID":"pink"}` expecting `widgetColorID = "pink"`, `appColor = .system`; delete `emptyTabsDecodeToDefaultThree`; `sharedStoreRoundTripsSettings` sets `appColor = .dark` instead of `trainLabel`/`tabs`.
`FormattingTests`: `trainTimeFormats` → `#expect(USFormat.trainTime(time, now: Self.t) == "4m")`; past/under-a-minute → `"0m"`; `updatedFormats` drops the `.exact` line and calls `updated(fetchedAt:now:)`.
`BoardBuilderTests`: delete `lastStopLabelsUseCatalogNameAndSplitRows`, `lastStopLabelLeavesPathHeadsign`, `railRowsIgnoreTrainLabelSetting`; drop `trainLabel: .direction` from the two `tracked` calls.
`RailTests.railLastStopNamesStayWithinMode`: drop `label: .lastStop`, assertions unchanged.
`WidgetSourceTests`: delete `fixedStationBothDirections`, `fixedStationKeepsDirection`, `unknownStationNeedsSetup`, `fixedStationIgnoresSystems`; rename `savedPlaceAndStationSourcesNeverVacation` → `savedPlaceSourceNeverVacation` and drop its `.station` line.

- [ ] **Step 2: Run tests, confirm they fail to compile**

Run: `cd TracksideCore && swift test 2>&1 | tail -15`
Expected: compile errors (e.g. extra argument `label`, `trainTime` missing `format`).

- [ ] **Step 3: Implement the core removals**

- `AppSettings`: delete the five enums except `AppColor`, the seven fields, their `CodingKeys` and decode lines, and `defaultTabs`. Unknown keys are already ignored by the keyed container.
- `BoardBuilder`: remove the `label`/`trainLabel` parameters. Subway always groups by `(route, direction)` (key label `""`). Split `rowLabel` into a private `lastStopName(for:station:catalog:) -> String?` used by `railLabel` (rail falls back to the direction label when nil, as today) and a private direction-label function used for subway (PATH → `headsign`, else `stopLabels` / `northLabel`/`southLabel` as today). Update the doc comment that mentions the Train label setting.
- `USFormat`: `trainTime(_:now:)` returns `"\(minutes)m"`; `updated(fetchedAt:now:)` keeps the relative branch only. Keep `clock`, `shortClock`, `railTime`, `minutes(until:now:)`.
- `WidgetSource`: delete `.station` and its `resolve` branch.

- [ ] **Step 4: Run tests, confirm they pass**

Run: `cd TracksideCore && swift test 2>&1 | tail -15`
Expected: `Test run with N tests passed` and zero failures; `timesSquareSevenTrainLabels`, `railLastStopNamesStayWithinMode`, `removedKeysAreIgnored` among them.
Also: `grep -rnE "TrainLabel|StationDisplay|TimeFormat|UpdatedFormat|AppTab|openMapsOnTap|preferGoogleMaps|\.lastStop\b" TracksideCore/Sources TracksideCore/Tests` → no output.

- [ ] **Step 5: Commit**

```bash
git add TracksideCore
git commit -m "refactor(core): drop train label, both directions, time/updated format, maps and tab settings; drop station widget source"
```

### Task 2: App, widget and shared targets

**Files:**
- Modify: `Trackside/SettingsView.swift` (sections Train label, Both directions, Time format, Last updated, Maps; `ManageTabsView`; `previewRow`, `directionPreview`, `miniCard`, `previewNow` if unused; widget toggle label + footer)
- Modify: `Trackside/StationCardView.swift` (`stationDisplay` split at :18; `mapsButton` `.disabled`; `rows` label; `updatedText` → `"Updated " + USFormat.updated(...)`; `openMaps` Apple-only; `trainTime` call)
- Modify: `Trackside/TracksideApp.swift` (tabs)
- Modify: `Trackside/SearchView.swift:26-29`
- Modify: `TracksideWidgets/ConfigIntent.swift`, `TransitEntry.swift`, `TransitWidget.swift:91`, `Views/MediumView.swift:20`, `Views/RectangularView.swift:25`, `Views/CircularView.swift:29-45`
- Modify: `Shared/TrackIntent.swift:32`, `Shared/LiveActivityController.swift:48`
- Log: `docs/build-logs/streamline-settings.txt`

**Interfaces:**
- Consumes: everything in Task 1's Produces block.
- Produces: `enum AppTab: String, CaseIterable { case nearby, saved, search }` declared in `Trackside/TracksideApp.swift` next to its existing `title`/`icon` extension (app-only; DEBUG `-initialTab` hook keeps working).

- [ ] **Step 1: Settings screen**

Delete the four ChoiceCards sections, the Maps section and the `Manage tabs` link + `ManageTabsView`. Delete helpers that become unused. Toggle label `"Show ➤ / ♥ in widgets"`; footer drops `", 📌 always one station"` so it reads `"➤ Auto (…), ♥ always one saved place."` Keep `ChoiceCards` (App color uses it).

- [ ] **Step 2: Cards, tabs, search**

- `StationCardView`: body always shows one card; `mapsButton` never disabled; `openMaps` always opens `maps://?daddr=…&dirflg=w`.
- `TracksideApp`: `ForEach(AppTab.allCases, …)`; delete the `.onChange(of: model.settings.tabs)`, the `tabs.contains` guards (denied location → `selection = .search` unconditionally).
- `SearchView`: one `Text("Search any station by name.")`; delete the `rail` local.

- [ ] **Step 3: Widgets and shared**

- `ConfigIntent`: delete `SourceEntity.station`, the `"station"` branches in `from(id:)` and `widgetSource`, and the station results in `entities(matching:)` (keep `fixed`; drop the `catalog.search` call and `enabled`). Update the ID doc comment and `IntentDescription` to `"Live train times for a saved place or the nearest station."`. `SourceEntity.from` returning nil for an old `station.*` ID makes `configuration.source` nil → `.auto` in `TransitProvider:56`.
- `TransitEntry`: drop `case .station` in `placeIcon` and 📌 in its doc comment; `rows` drops `label:`; `updatedText` relative only (`isOld` branch unchanged).
- `TransitWidget:91`: `USFormat.trainTime(time, now: entry.date)`. Medium/Rectangular `maxTimes`: drop the `timeFormat == .clock ||` term. `CircularView`: show `"min"` whenever `!entry.isRail`; `bigText` subway branch → `prefix + String(USFormat.minutes(until: time, now: entry.date))`. Update the `TimesView` / header comments mentioning 📌.
- `TrackIntent`, `LiveActivityController`: drop `trainLabel:`.

- [ ] **Step 4: Verify no references and build**

Run: `cd /Users/normanhoang/repos/trackside && grep -rnE "trainLabel|stationDisplay|timeFormat|updatedFormat|openMapsOnTap|preferGoogleMaps|settings\.tabs|📌|Prefer Google|Manage tabs|\"station\\." Trackside TracksideWidgets Shared TracksideCore/Sources`
Expected: no output.
Run: `xcodegen generate 2>&1 | tail -15` then `xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build 2>&1 | tail -15`
Expected: `** BUILD SUCCEEDED **`, no new warnings about unused variables.

- [ ] **Step 5: Simulator check**

Boot with `xcrun simctl boot <UDID>`, `simctl install`, `simctl location set <UDID> 40.7559,-73.9871`, launch with `-initialTab settings`, screenshot; then `-initialTab search`, screenshot; then `-initialTab nearby`, screenshot.
Expected: Settings has none of Train label, Both directions, Time format, Last updated, Maps, Manage tabs, and shows "Show ➤ / ♥ in widgets"; Search shows "Search any station by name."; Nearby cards show "Downtown"-style labels, `"4m"` times, "Updated now/…m ago". Save screenshots to the scratchpad and look at them. Widget Edit mode isn't checked here (needs taps); give Norman exact steps in the final report.
Append the last 15 lines of xcodegen, xcodebuild and `swift test` to `docs/build-logs/streamline-settings.txt`.

- [ ] **Step 6: Commit**

```bash
git add Trackside TracksideWidgets Shared docs/build-logs/streamline-settings.txt
git commit -m "feat(app): remove streamlined settings, fixed tabs, no pinned-station widgets"
```

### Task 3: Docs

**Files:**
- Modify: `README.md:15-16`, `docs/privacy.html:16,33`, `store_listing.md` (line 112 and any other removed-option mention), `docs/superpowers/rulings.md` (append)

- [ ] **Step 1: Edit docs**

- README: subway and PATH time column → `minutes`. Check the rest of README for removed options.
- privacy.html: `"Last updated November 24, 2026"`; line 33 → `If you tap a station, the app opens Apple Maps for walking directions. Once you leave the app, Apple's privacy policy applies.`
- store_listing.md: delete `• Or pin a widget to one station, like your morning stop`; grep it for `Google`, `clock`, `tabs`, `last stop`, `direction` options and remove any line selling a removed option (rail "clock time + track" stays).
- rulings.md, append:
  `R22. Streamlined settings (Norman, 2026-11-24; docs/superpowers/specs/2026-11-24-streamline-settings-design.md). Removed: Train label (Direction kept), Both directions (one card), Time format (minutes), Last updated (relative), Maps toggles (tap opens Apple Maps), Manage tabs (Nearby, Saved, Search), and the 📌 station widget source (old station widgets show Auto). Supersedes the spec's Settings rows and widget-source text for these. Cost if wrong: re-adding a setting.`

- [ ] **Step 2: Verify**

Run: `grep -nE "📌|pin a widget|Google Maps|Time format|clock time per" README.md docs/privacy.html store_listing.md`
Expected: no output.

- [ ] **Step 3: Commit and push**

```bash
git add README.md docs/privacy.html store_listing.md docs/superpowers/rulings.md docs/superpowers/plans/2026-11-24-streamline-settings.md
git commit -m "docs: streamlined settings (R22)"
git push origin master
```
