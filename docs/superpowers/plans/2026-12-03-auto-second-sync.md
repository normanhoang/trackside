# Auto (2nd closest) avoids Auto's shown station — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 2nd closest also skips the station the plain Auto widget last showed (within 1 hour).

**Architecture:** New `AutoShown` record in `SharedStore` (`auto-shown.json`), written by `TransitProvider` for plain Auto boards, read by `SourceResolver` for `.autoSecond`.

**Tech Stack:** Swift 6, Swift Testing, WidgetKit.

**Spec:** `docs/superpowers/specs/2026-12-03-auto-second-sync-design.md`

## Global Constraints

- Plain Auto behavior unchanged; all 208 existing tests stay green.
- Failing test first for TracksideCore.
- Only widgets write `auto-shown.json`; the app never does.
- Staleness cutoff exactly 3600 s (`now - at <= 3600` counts as fresh).

## Review Focus

1. Auto's shown station equals Auto's current pick → 2nd still returns a station (no empty result) → covered by limit math; `secondSkipsFreshAutoShown` uses a different station.
2. `autoShown` set but no location → 2nd still `.needsSetup` (existing `secondWithNoLocationIgnoresLastUsedPlace`).
3. App's Nearby screen resolving `.auto(mode: nil)` must not write `autoShown` → write lives only in `TransitProvider`.
4. Corrupt `auto-shown.json` reads as nil → `read` already returns nil on decode failure.
5. Auto Subway widget must not write → provider checks `source == .auto(mode: nil)`.

---

### Task 1: Core — AutoShown store + resolver skip

**Files:**
- Modify: `TracksideCore/Sources/TracksideCore/Store/SharedStore.swift`
- Modify: `TracksideCore/Sources/TracksideCore/Places/WidgetSource.swift`
- Test: `TracksideCore/Tests/TracksideCoreTests/WidgetSourceTests.swift`, `TracksideCore/Tests/TracksideCoreTests/SharedStoreTests.swift` (append; create if absent)

**Interfaces:**
- Produces: `public struct AutoShown: Codable, Sendable, Equatable { public let stationID: String; public let at: Date; public init(stationID:at:) }`; `SharedStore.autoShown: AutoShown? { get set }`; `SourceResolver.resolve(_:location:store:catalog:settings:now: Date = Date())`.

- [ ] **Step 1: Failing tests**

```swift
// WidgetSourceTests.swift
@Test func secondSkipsFreshAutoShown() throws {
    let store = makeStore()
    let l = loc()
    let near = autoStations(l, limit: 3)
    store.autoShown = AutoShown(stationID: near[1].id, at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: l, store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0.addingTimeInterval(3600))
    #expect(board(r)?.station.id == near[2].id)
}

@Test func secondIgnoresStaleAutoShown() throws {
    let store = makeStore()
    let l = loc()
    let near = autoStations(l, limit: 2)
    store.autoShown = AutoShown(stationID: near[1].id, at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: l, store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0.addingTimeInterval(3601))
    #expect(board(r)?.station.id == near[1].id)
}

// SharedStoreTests.swift (use that file's temp-store helper)
@Test func autoShownRoundTrips() {
    let store = /* temp store */
    #expect(store.autoShown == nil)
    let v = AutoShown(stationID: "complex-441", at: Date(timeIntervalSince1970: 1_800_000_000))
    store.autoShown = v
    #expect(store.autoShown == v)
}
```

- [ ] **Step 2: Run, expect build failure** — `cd TracksideCore && swift test 2>&1 | tail -15` → `cannot find 'AutoShown' in scope`.

- [ ] **Step 3: Implement**
  - `SharedStore`: `AutoShown` struct (top of file, next to `StationSnapshot`); `autoShown` property reading/writing `file("auto-shown.json")` under the lock; doc comment lists the file.
  - `SourceResolver.resolve` gains `now: Date = Date()`, passed to `resolveAuto`. In `resolveAuto`, when `rank == 1`, compute `shown = store.autoShown.flatMap { now.timeIntervalSince($0.at) <= 3600 ? $0.stationID : nil }`; the station loop also skips `shown`, and its `limit` adds 1.

- [ ] **Step 4: Run all** — expect `Test run with 211 tests … passed`.

- [ ] **Step 5: Commit** — `git commit -m "feat(core): 2nd closest skips the station Auto last showed" -- <files>`.

### Task 2: Widget writes, docs, ship

**Files:** `TracksideWidgets/TransitProvider.swift` (after `resolution` is computed in `load`), `CLAUDE.md` (widget-writes rule + test count), `docs/build-logs/auto-second-sync.txt`.

- [ ] **Step 1:** In `load`, after resolving: `if source == .auto(mode: nil), case .board(let b) = resolution { store.autoShown = AutoShown(stationID: b.station.id, at: now) }`. Update the "Our only direct store write" comment.
- [ ] **Step 2:** CLAUDE.md: "Keep widget-side writes to `lastKnownLocation`, `autoShown` (`auto-shown.json`) and `widget-log.json`"; test count → 211.
- [ ] **Step 3:** `xcodegen generate`, Simulator `xcodebuild … build` → `** BUILD SUCCEEDED **`; save last 15 lines of xcodegen/xcodebuild/swift test to `docs/build-logs/auto-second-sync.txt`.
- [ ] **Step 4:** Build + install on Norman's iPhone (Simulator can't apply widget choices). Norman checks both widgets still differ.
- [ ] **Step 5:** Commit `feat(widgets): Auto records the station it shows` (pathspec only), push `master` after Norman confirms.
