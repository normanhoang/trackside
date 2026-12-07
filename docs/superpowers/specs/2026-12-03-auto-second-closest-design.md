# Auto (2nd closest) widget source — design

Date: 2026-12-03 · Size: small change

## Why

Norman wants two widgets side by side: one on **Auto** (closest) and one on
**Auto (2nd closest)**, so the next-best station is visible without opening the
app. One new source only; no per-system variants (no 2nd-closest Subway, PATH,
LIRR or Metro-North).

## Goals / non-goals

- Goal: the two widgets never show the same station.
- Goal: plain Auto behaves exactly as today (existing tests stay green).
- Non-goal: 2nd closest per system; 3rd closest or a general "Nth" option.
- Anti-goal: the 2nd widget changing what plain Auto shows (e.g. by writing
  `lastUsedPlaceID`).

## Behavior (revised 2026-12-03 after on-phone test)

Auto (2nd closest) shows **the nearest station that isn't plain Auto's
station**, in the Auto include systems. Saved places only affect plain Auto.

- Auto shows a saved place in range → 2nd closest shows the nearest station
  other than that place's station (never another saved place).
- Auto shows the nearest station → 2nd closest shows the second-nearest.
- Since 2026-12-06 it prefers a station with a train Auto's doesn't have:
  `2026-12-06-auto-second-different-trains-design.md`.

Example: at home inside "Home → 23 St", Auto shows Home; 2nd closest shows the
nearest station that isn't 23 St, even if "Work NJ" is also within the
Favorites distance.

The first version ranked a second in-range saved place above stations
("next thing Auto would have picked"). On Norman's phone that showed Work NJ
next to Home, which he ruled wrong.

## Approaches

1. **Picked:** new `WidgetSource.autoSecond`; refactor `resolveAuto` to build
   the ranked candidate list and take index 0 or 1. One rule for both widgets,
   so they can't drift. `WidgetSource` is never persisted (widgets store the
   entity ID string), so the new case needs no migration.
2. Separate `resolveAutoSecond` that runs Auto and re-searches excluding its
   result. Leaves old code alone, but duplicates the selection rules.
3. Rejected: `rank:` on `.auto(mode:)`. Invites the per-system variants Norman
   doesn't want and touches every call site.

## Edge cases (Claude's calls)

- **Vacation mode:** when Auto would return vacation, 2nd closest is in
  vacation too, but its fallback is the next saved place (in list order) on a
  different station from Auto's fallback; none → "No transit nearby"
  (Norman, 2026-12-03, so the two don't duplicate). When Auto shows an
  in-range place, 2nd closest never goes to vacation.
- **No location:** Auto's `lastUsedPlaceID` fallback doesn't apply; 2nd closest
  returns `.needsSetup`.
- **`lastUsedPlaceID`:** written only by plain Auto.
- **Picker:** entity ID `auto-2nd`, title "Auto (2nd closest)", subtitle
  "Nearest station other than Auto's", listed right after Auto. Place
  icon ➤, same as Auto.

## Constraints

- TracksideCore change: failing test first (CLAUDE.md).
- Tests to add: 2nd = 2nd-nearest station when no place in range; 2nd skips the
  in-range place's station; 2nd ignores other in-range places; 2nd doesn't set `lastUsedPlaceID`; vacation and no-location cases.
- Simulator verify: two widgets via `simctl location set`; adding/configuring
  widgets in Edit mode is left to Norman with exact steps.

## Left to the builder

Helper names and structure inside `SourceResolver`; whether `NearbyView` needs
any change (it shouldn't).
