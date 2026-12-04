# Nearest Two widget (Large) — design

Date: 2026-12-04 · Size: small change · Builds on
`2026-12-03-auto-second-closest-design.md` and `2026-12-03-auto-second-sync-design.md`

## Why

Norman: "If the user selects a Large size widget, there can be an option for
Auto (closest + 2nd closest)." One Large widget instead of two side by side.
The App Intents picker can't vary by widget size, so it's a separate widget
kind (Norman picked A), Large only, with nothing to configure.

## Goals / non-goals

- Goal: one Large widget shows the Auto board on top and the Auto (2nd
  closest) board below, never the same station.
- Goal: the existing "Trains" widget behaves exactly as today.
- Non-goal: configuring the halves (per-system, saved places); other sizes.
- Anti-goal: a second copy of the load/fetch/timeline logic that drifts.

## Approaches

1. **Picked:** new `NearestTwoWidget` (`StaticConfiguration`, kind
   `"NearestTwoWidget"`, `.systemLarge` only). Move `TransitProvider.load`'s
   body into a shared `load(source: WidgetSource, family:, recordAutoShown:, log:)`
   that the Trains provider calls with its configured source and the new
   provider calls twice. One tested path for location, freshness and logging.
2. Separate provider from scratch: leaves the old one untouched but duplicates
   ~80 lines (location write, fetch reuse, timeline dates, log). Not done.

## Design

- **Halves:** top = `.auto(mode: nil)`, bottom = `.autoSecond`, each a full
  `TransitEntry` resolved by the existing rules (Home in range, vacation
  fallback, setup message). Loaded in that order, top first, so the top's
  `autoShown` write lands before the bottom resolves.
- **Records `autoShown`:** yes, the top half writes it on timeline reloads (not
  previews), same as a plain Auto widget: a separate 2nd-closest widget then
  avoids it too.
- **Entry:** `NearestTwoEntry { date; top: TransitEntry; bottom: TransitEntry }`.
  Timeline dates = union of both halves' dates; at each date each half uses its
  latest entry at or before that date. Reload policy = the earlier of the two
  halves' reload dates.
- **View:** `VStack { MediumView(top); Divider; MediumView(bottom) }`, each half
  4 rows (Medium layout, `size: .medium`), with its own header (➤ icon, title,
  "1m ago", ↻). One `homeScreenStyle` background for the whole widget. A half in
  a message state shows its `MessageView` in that half.
- **Gallery:** name "Nearest Two", description "Closest and 2nd-closest
  stations, stacked."
- **Log:** both halves append to `widget-log.json` with family `large`.
- **Bundle:** `NearestTwoWidget()` added to `TracksideWidgetsBundle`.

## Constraints

- No TracksideCore change, so tests stay at 215 and no new core test.
- Verify: Simulator build succeeds; on-phone check by Norman (Simulator widget
  config bug doesn't affect this widget, since it has no configuration, so a
  Simulator screenshot is attempted too).

## Left to the builder

Helper names, where `NearestTwoEntry` and the provider live (new file
`TracksideWidgets/NearestTwoWidget.swift`), divider styling.
