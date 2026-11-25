# LIRR + Metro-North — Design

Date: 2026-11-21 · Owner: Norman Hoang · Status: approved by Norman 2026-11-21 (he built R1; ruling R16)
Extends: `2026-11-19-nyc-transit-widget-design.md` (moves LIRR and Metro-North
out of its non-goals). Everything not mentioned here keeps that spec's rules.

## Why

Norman rides LIRR and Metro-North rarely (special occasions), but wants the app
to be general enough for other users when it goes to the App Store. The typical
railroad user is a suburban commuter who boards at the same station every day,
plus city riders who take a train now and then. Manhattan riders must not lose
their subway widgets to Penn Station or Grand Central.

Success: a Long Island or Westchester commuter can see their next train, its
departure time and track on a widget or Live Activity, set up the same way as
subway; a Manhattan subway rider who never turns railroads on in Auto sees no
change at all.

## Goals

1. **Two new modes, LIRR and Metro-North**, everywhere subway and PATH work:
   Nearby, Search, saved places, widgets (all four families), Live Activity,
   alerts.
2. **Systems setting:** four switches (MTA Subway, PATH, LIRR, Metro-North).
   A system that is off is hidden from lists and Auto: Nearby, Search, the
   Nearby/Search filter, Edit Widget station choices, plain Auto. At least one
   must stay on. Default: all four on. *(Claude's call, from the builder
   check:)* things the user picked on purpose keep working when their system
   is turned off — a widget set to a specific station, a saved place (and a
   widget set to it), a running Live Activity. An "Auto Subway" / "Auto PATH"
   widget whose system is off shows "Turn on MTA Subway in Settings" (or
   PATH) instead of a board.
3. **"Auto widgets include" setting:** four switches, one per system, in
   Settings (one global choice, not per widget; Norman picked this). Default:
   Subway + PATH on, LIRR + Metro-North off. A system that is off in Systems
   shows its Auto switch greyed out and is excluded regardless; the greyed
   switch keeps its stored value for when the system comes back. *(Claude's
   call:)* the **effective Auto set** = Auto include ∩ Systems; if that is
   empty (e.g. only LIRR on in Systems, LIRR off in Auto include), Auto uses
   every enabled system, and Settings shows a footer line saying so.
4. **Railroad rows show clock time + track** ("8:51 PM · Trk 4"), ignoring the
   Time format setting (Norman's call). Track is omitted when the feed has
   none.

## Non-goals

- MTA buses, NYC Ferry, NJ Transit, Amtrak (still later).
- Schedule-based times. Only live feed times are shown, same as subway.
- Fares, ticketing, peak/off-peak, car counts, train numbers.
- Per-widget Auto system choices (Norman chose one global setting instead).

## Anti-goals

- An Auto widget near Penn Station / Grand Central / Harlem-125 St that
  silently switches from the subway to a railroad for a user who didn't ask.
- A confident wrong time: showing a train that already departed, or a track
  that isn't from the feed.
- Clutter: rows must still fit the existing caps (small 3, medium 4,
  circular 1, Live Activity 1 + 2).
- A Manhattan rider seeing railroad stations in Nearby or Search without
  asking (Norman picked hiding them by default; see Nearby and Search).

## Data (verified 2026-11-21, no API key)

- **Live:** GTFS-realtime protobuf, same server as subway.
  - LIRR `https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/lirr%2Fgtfs-lirr`
    (131 trips on 13 branches at check time).
  - Metro-North `.../mtagtfsfeeds/mnr%2Fgtfs-mnr` (201 trips on 6 lines).
  - Each stop_time_update carries an MTA extension, field **1005**, with
    sub-field 1 = track (string, e.g. "17") and sub-field 2 = status (string,
    e.g. "Departed", "On-Time"). Either may be absent.
  - LIRR trips carry `direction_id` (1 = toward the city: e.g. a trip ending at
    Grand Central has 1; Penn Station → Port Washington has 0). Metro-North
    trips have **no** `direction_id`.
  - Stop IDs are plain numbers with no N/S suffix. The origin stop often has
    only a departure time, no arrival time.
  - Realtime trip IDs do not match the static GTFS trip IDs (Metro-North
    especially), so the static `trips.txt` cannot be joined for direction or
    headsign.
- **Static (stations, routes, colors):** `https://rrgtfsfeeds.s3.amazonaws.com/gtfslirr.zip`
  (127 stops) and `.../gtfsmnr.zip` (114 stops). `routes.txt` has names and
  official colors (e.g. LIRR Babylon `00985F`, MNR Hudson `009B3A`, Harlem
  `0039A6`, New Haven line + branches `EE0034`).
- **Alerts:** `.../mtagtfsfeeds/camsys%2Flirr-alerts.json` and
  `camsys%2Fmnr-alerts.json` (both return 200). Same allow-list as subway:
  Delays, Expect Delays, Part Suspended, Suspended.

## How it behaves

### Rows

```
Jamaica                         as of 8:42 PM ↻
 PW  Port Washington    8:51 PM · Trk 4
 RON Ronkonkoma         8:55 PM · Trk 6
 BAB Babylon            9:03 PM · Trk 3
 PW  Penn Station       8:49 PM · Trk 1
```

- **One train per row** (Claude's call, matching the sketch Norman saw): a
  railroad board is a departure list, so rows are the next departures, each
  with its own time and track, soonest first, capped as usual. BoardRow /
  Arrival / the Live Activity state need a per-train track for this.
- **Label = the trip's last stop name**, always, for both railroads (the Train
  label setting does not apply to them). Uses the existing `lastStopID`.
- **Badge = branch/line code** in the official color from `routes.txt`.
  Codes — LIRR: BAB Babylon, HEM Hempstead, OB Oyster Bay, RON Ronkonkoma,
  MTK Montauk, LB Long Beach, FR Far Rockaway, WH West Hempstead,
  PW Port Washington, PJ Port Jefferson, BP Belmont Park, CTZ City Terminal
  Zone, GP Greenport. Metro-North: HUD Hudson, HAR Harlem, NH New Haven,
  NC New Canaan, DAN Danbury, WAT Waterbury. The badge must fit 2–3 letters
  (pill, not circle). The badge is always the branch code, including on
  city-bound trains (a Port Washington train to Penn shows PW).
- **Route IDs are namespaced by these codes.** `Arrival.route` for railroads is
  the code (`"BAB"`), never the raw GTFS route_id, because LIRR's `"1"`, `"2"`
  … collide with subway routes 1–7 in colors, filters and alert matching. The
  codes don't collide with subway or PATH route IDs.
- **Time = departure time** (falls back to arrival when departure is absent).
- **Dropped:** stops whose status is "Departed"; trips that end at this
  station (arrivals into a terminal like Penn Station or Grand Central are not
  departures); times in the past (existing rule).
- **Direction** (used by saved places, the Edit Widget station choice and
  "Separate" display): reuses `Direction` — `.north` = **To the city**,
  `.south` = **From the city**. LIRR: from `direction_id` (1 → to the city).
  Metro-North: to the city when the trip's last stop is Grand Central. Station
  `northLabel`/`southLabel` = "To the city" / "From the city".
- **Freshness, "as of", ↻, alerts ⚠︎:** unchanged rules (2 min dimmed, 10 min
  `--`; R21 later moved the widgets' `--` to 30 min).

### Widgets and Live Activity

- Rows use clock time + track in every family (one train per row); circular shows badge + clock time
  (e.g. "8:51"). Exact fitting is the builder's call within the caps.
- **Live Activity** on a railroad row: big text is the departure clock time and
  track ("8:51 PM · Trk 4"), then the following trains on the same branch to
  the same last stop as clock times, station name and "as of". Stale/ended
  rules unchanged.

### Settings

```
SYSTEMS
  MTA Subway                    [on]
  PATH                          [on]
  LIRR                          [on]
  Metro-North                   [on]

AUTO WIDGETS INCLUDE
  MTA Subway                    [on]
  PATH                          [on]
  LIRR                          [off]
  Metro-North                   [off]
  Auto widgets near Penn Station or Grand Central keep showing the
  subway unless LIRR / Metro-North are on here.
```

### Auto resolution

- Plain **Auto** = nearest station among systems that are on in both Systems
  and Auto widgets include. Saved places still win when you're near one, for
  any enabled system (a commuter who saves their home LIRR station gets it in
  Auto even with LIRR off in Auto include — the saved place is an explicit
  choice).
- The per-widget **Auto Subway** / **Auto PATH** / **Auto LIRR** / **Auto
  Metro-North** choices narrow one widget to that system (still subject to
  Systems). *(Auto LIRR / Auto Metro-North added 2026-11-21 at Norman's
  request; see ruling R18.)*
- **Vacation mode** measures "far from transit" against the systems Auto
  includes (so a suburban user with LIRR in Auto isn't in vacation mode next to
  their LIRR station).

### Nearby and Search (Norman picked: hide railroads unless asked)

> Superseded by ruling R26 (2026-11-25): "All" is now every system on in Systems.

- **"All" = the effective Auto set**, not every enabled system. With the
  defaults, Nearby and Search behave exactly as today for city riders.
- The filter lists every system that is on in Systems; picking LIRR or
  Metro-North shows that system's stations even when it isn't in Auto
  include. Search gets the same filter (Claude's call, so railroad stations
  can be found without changing Auto settings).
- Two filter choices or fewer besides All: segmented control as today. More:
  a menu button ("All ▾" / "LIRR ▾").

## Constraints

- TransitCore stays pure Foundation + SwiftProtobuf, tested on the Pi with
  `swift test` (Swift Testing, saved fixtures, no network). Core behavior
  changes start from a failing test (CLAUDE.md).
- Existing saved JSON must keep decoding: new `AppSettings` keys are optional
  with the defaults above; `Mode` gains cases without changing the existing raw
  values.
- Existing widget configurations keep working unchanged.
- No new third-party dependencies. Station JSON is generated by a Python 3
  stdlib script, committed, like `subway_stations.json`.
- Location rules unchanged (When In Use + `NSWidgetWantsLocation`).

## Approaches considered

1. **Two new modes sharing one railroad parser (picked).** Both feeds are the
   same format with the same MTA extension; one parser plus per-railroad
   station lists and feed URLs.
2. **A separate parser per railroad.** Same format twice; duplication with no
   gain. Dropped.
3. **Static schedules adjusted by live data.** Much heavier; the live feeds
   already list every upcoming stop per train, so static data is only needed
   for station names, locations and route colors. Dropped.

Nearby/Search: Norman picked hiding railroads unless asked ("All" follows
Auto include) over showing every enabled system by default.

Auto behavior: Norman picked a Settings switch over (A) railroads always in
Auto and (B) railroads only via saved places / explicit choices; then chose
per-system switches set once in Settings over per-widget switches in Edit
Widget.

## Left to the builder

- How to read extension field 1005 (vendored MTA proto extension vs reading
  SwiftProtobuf unknown fields).
- Station ID format (e.g. `lirr-237`, `mnr-1`) and the station JSON shape,
  provided the `Station` model stays compatible.
- Avoiding duplicate downloads when Nearby refreshes several railroad stations
  that share one feed.
- Exact small/circular widget layouts for railroad rows within the caps.
- Task breakdown (expected: core + data script, then app/settings, then
  widgets + Live Activity).
