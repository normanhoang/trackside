# Auto (2nd closest) prefers a station with different trains — design

Date: 2026-12-06 · Size: small change · Builds on
`2026-12-03-auto-second-closest-design.md`, `2026-12-03-auto-second-sync-design.md`

## Why

At home (Auto = 110 St–Malcolm X Plaza, 2/3), 2nd closest shows 116 St (2/3):
the same trains one stop up, so it adds nothing. Norman wants the closest
station that has different trains: here Cathedral Pkwy (110 St), B/C, 559 m.

## Goals / non-goals

- Goal: 2nd closest (standalone widget and Nearest Two's bottom half) shows the
  nearest station with **at least one train Auto's station doesn't have**
  (Norman picked B over "no shared trains": 50 St C/E counts next to
  Columbus Circle A/B/C/D/1 because of the E).
- Goal: plain Auto unchanged.
- Non-goal: a setting to turn this off; changing vacation or no-location rules.
- Anti-goal: 2nd closest going blank when no such station is near.

## Approaches

1. **Picked:** filter inside `SourceResolver.resolveAuto` for rank 1, looking up
   routes in the catalog. Consistent between the two widget kinds.
2. Store the routes Auto shows in `autoShown`. Rejected: with a saved place
   that hides a train (e.g. the 3), 116 St 2/3 would count as "different"
   because of the hidden 3, which is exactly the case Norman doesn't want; also
   changes a stored file.

## Behavior

- **Reference trains R** = all daytime routes (`Station.routes`) of Auto's pick
  (the in-range place's station or the nearest station), plus those of the
  fresh `autoShown` station (≤ 1 h, looked up with `catalog.station(id:)`).
  A saved place's hidden routes are **not** subtracted (Claude's call, Norman
  agreed).
- **Pick:** among the nearest 30 stations in Auto's include systems, in
  distance order, skipping Auto's pick and the `autoShown` station, the first
  whose routes contain a route not in R.
- **Fallback:** none of the 30 qualifies → today's rule (nearest station that
  isn't Auto's pick or the `autoShown` station).
- PATH / LIRR / Metro-North route keys never match subway ones, so those
  stations always count as different when Auto shows a subway station.
- Vacation, no location, `lastUsedPlaceID`, `systemOff`: unchanged.

## Tests (core, failing first)

- Home case: location at 110 St–Malcolm X Plaza → 2nd = Cathedral Pkwy (110 St).
- Partial overlap counts: a station sharing some routes with Auto's but adding
  one is picked over farther all-new stations.
- Reference includes the fresh `autoShown` station's routes.
- Place with hidden routes: hidden routes still count as Auto's.
- Fallback: when no station in range adds a train, result = plain 2nd closest.
- Existing 2nd-closest tests that assumed "2nd nearest" are updated where the
  2nd nearest shares all its trains with the nearest (ledgered).

## Left to the builder

Helper names; how the fallback case is set up in tests (e.g. restricting
`autoModes`); keeping the limit constant (30) named in `SourceResolver`.
