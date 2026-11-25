# Saved places in both directions — design (short)

Status: approved by Norman, 2026-11-25.

## Intent

At a place like Work, Norman sometimes goes uptown (home) and sometimes
downtown (the gym). He decides at the station, so the place's board and
widgets need to show both directions at a glance. Today a saved place holds
one direction.

## Goals

- A saved place can show uptown trains, downtown trains, or both. This applies
  to the subway, PATH, LIRR and Metro-North, using each station's own labels
  ("To NY" / "To NJ", "To the city" / "From the city").
- **New places** start with both directions on and every route checked in each.
- **The editor:** the direction control switches between the two route lists.
  Each direction keeps its own checks, so a place can be uptown only, downtown
  only, or a mix of both.
- **One rule across the whole place:** a direction is on while at least one of
  its routes is checked, and at least one route stays checked across the place.
- **Boards and widgets** list every train whose route is checked for its
  direction, soonest first, mixed together like station cards in the app
  (Norman's choice). Rows aren't split by direction.

## Non-goals

- No change to Nearby, Search or Auto widget boards. Auto still picks a saved
  place you're near, and that place shows whatever directions it has on.
- No change to the Live Activity: it tracks one row, as now.
- No per-direction split of widget rows (rejected in favor of soonest first).

## Anti-goals

- Existing places must not change what they show. A place saved as "Uptown,
  1 and 2 only" still shows exactly that after the update, until Norman edits it.
- A place must never end up with no routes checked, and its board must never
  come back empty because of its settings.
- An end station must still offer only the direction trains leave in (R23).

## Approaches

- **Per-direction checks stored on the place (chosen).** Each place stores the
  directions that are on and a hidden-routes set for each direction. Boards show
  a train when its direction is on and its route isn't hidden for that direction.
- Two hidden one-direction places behind each saved place: rejected. Saved place
  order, "Favorites first within" and widget choices all assume one place per
  entry.
- A "both directions" flag with one shared route list: rejected. It loses each
  direction's own checks, which Norman asked for.

## Decisions

- **Data (TracksideCore `SavedPlace`):** `direction` and `hiddenRoutes` are
  replaced by `directions: Set<Direction>` (the directions that are on, never
  empty) and `hiddenNorth` / `hiddenSouth: Set<String>`. A route is checked when
  its direction is in `directions` and it isn't in that direction's hidden set.
- **Converting existing places:** an old `places.json` entry (with
  `direction` and `hiddenRoutes`) decodes as `directions = [direction]`, with
  `hiddenRoutes` becoming that direction's hidden set and the other direction's
  set empty. The other direction is off, so nothing changes. Places are written
  in the new form from then on. Tests cover old JSON.
- **Editor behavior:**
  - Unchecking the last checked route of a direction turns that direction off.
  - Checking a route in a direction that is off turns it on with only that route
    checked.
  - The last checked route of the whole place can't be unchecked (that toggle is
    disabled, as today).
  - At an end station only its one direction is shown (R23). Its routes start
    checked.
  - The footer says which directions are on, e.g. "Showing Uptown and Downtown."
- **Board (`SourceResolver`):**
  - The place's on directions are kept only if the station has trains leaving
    that way. If none are left (e.g. an old "Last Stop" choice), the place falls
    back to the station's directions, with every route checked.
  - Checked routes for each direction are the station's `routes(toward:)` minus
    that direction's hidden set. PATH keeps the R23 exception: all its routes
    minus hidden, because the feed labels each train's direction.
  - If no route is checked for any on direction, the board falls back to every
    departing route, so it is never empty.
  - `ResolvedBoard.direction` is set only when exactly one direction is on. The
    card's direction label shows only then.
- **Rows:** BoardBuilder filters by (route, direction) instead of one route set,
  then sorts soonest first and caps by widget size as today.

## Left to the builder

- The exact shape of the per-direction filter on `ResolvedBoard` and in
  `BoardBuilder`. The existing `allowedRoutes` callers (header badges, alert
  filter) should use the union of checked routes.
- Editor layout details, as long as the behavior above holds.
- Verify: core tests (conversion, both-direction board, fallbacks), a Simulator
  build, and a Saved tab screenshot of a place with both directions on. Build
  logs go to `docs/build-logs/`.
