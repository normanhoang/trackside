# Auto (2nd closest) avoids what Auto is showing — design

Date: 2026-12-03 · Size: small change · Builds on
`2026-12-03-auto-second-closest-design.md`

## Why

Auto and Auto (2nd closest) widgets reload on separate iOS timelines (on
Norman's phone every 25–44 min, R21). While he's moving, Auto can still show
an old station X while 2nd closest reloads where X is now 2nd nearest, so both
show X until Auto reloads.

## Goal / non-goals

- Goal: 2nd closest never shows the station the Auto widget is currently
  showing, even when Auto is stale.
- Non-goal: forcing widgets to reload together (approach B below).
- Anti-goal: widget writes clobbering app data (CLAUDE.md `SharedStore` rule).

## Approaches

- **A (picked):** plain Auto widgets record the station they show; 2nd closest
  also skips it. Guarantees the two differ; worst case Auto is stale and 2nd is
  right. Costs one small file write per Auto reload.
- B: the widget calls `WidgetCenter.reloadTimelines(ofKind:)` when location
  moves. Spends iOS's reload budget on every Trackside widget and iOS may defer
  it, so repeats still happen. Not done.

## Design

- Core: `public struct AutoShown: Codable, Sendable { stationID: String; at: Date }`
  and `SharedStore.autoShown: AutoShown?`, stored in its own file
  `auto-shown.json` (not `state.json`, so it can't clobber app writes).
- Core: `SourceResolver.resolve` gains `now: Date = Date()`. For
  `.autoSecond`, a station is skipped if it is Auto's current pick (as today)
  **or** `store.autoShown.stationID` when `now - at <= 3600` s. Ignored past
  1 hour so a deleted Auto widget doesn't skew picks.
- Widget (`TransitProvider`): when the source is plain `.auto(mode: nil)` and
  the resolution is `.board`, write `store.autoShown = AutoShown(stationID:
  board.station.id, at: now)`. Not in the resolver: the app's Nearby screen
  also resolves `.auto(mode: nil)` and must not write. Auto Subway / PATH /
  LIRR / Metro-North widgets don't write. Setup and vacation states don't write.
- CLAUDE.md: widget-side writes rule gains `auto-shown.json` (`autoShown`).

## Tests (core, failing first)

- 2nd closest skips a fresh `autoShown` station (would otherwise be its pick).
- 2nd closest ignores `autoShown` older than 1 hour.
- 2nd closest unchanged when `autoShown` is nil (existing tests).
- `autoShown` round-trips through `SharedStore`, nil when the file is missing.
