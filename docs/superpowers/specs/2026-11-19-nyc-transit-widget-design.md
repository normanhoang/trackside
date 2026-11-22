# NYC Transit Widget — Design

Date: 2026-11-19 · Owner: Norman Hoang · Status: approved by Norman 2026-11-19

## Why

Norman wants to time when he walks out the door so he doesn't miss his train.
He wants to do that from a glance at his home or lock screen, without opening
the MTA app or Google Maps. The reference app is
[NYC Subway Widget](https://apps.apple.com/us/app/nyc-subway-widget/id6737175908).
It finds the nearest station and puts departures in a widget. Its users'
biggest complaint is widget times that freeze or go stale between refreshes.

Success: on a normal weekday morning Norman glances at his lock screen, sees
when the next downtown 2/3 leaves 110 St, and gets to the platform right as it
arrives.

## Goals (v1)

1. Live arrival times for **NYC Subway** and **PATH**.
2. **Home screen widgets** (small, medium) and **lock screen widgets**
   (rectangular, circular).
3. **Location in two ways:**
   - **Saved places** (home, work, gym, and so on). Each one has a pinned
     station, a pinned direction, and the routes you've chosen to show. When
     you're within a set radius of a saved place, an Auto widget shows that
     place's station.
   - **Anywhere else:** GPS picks the nearest station.
4. **Live Activity** (the lock screen and Dynamic Island card that counts down
   in real time), started by tapping "Track this" on a train or station. No
   auto-start.
5. A **companion app** with a Nearby list sorted by distance, a mode filter
   (All / Subway / PATH), saved places, station search, and inline service
   alerts.
6. **US units** throughout: miles and feet, 12-hour clock.

## Non-goals (v1)

- MTA buses, LIRR, Metro-North, NYC Ferry, NJ Transit. These are planned for
  later, so the data layer must not assume subway and PATH are the only
  modes.
- "Leave by" or walk-time math on the widgets. Widgets show train times
  only. Norman said so explicitly.
- Trip planning and route-finding.
- An offline system map.
- Any backend server. The phone reads the public feeds directly.
- Monetization or paywall.

## Anti-goals (a failure even if it technically works)

- **A confident number that's wrong.** A stale "4 min" that sends him out the
  door for a train that already left is worse than showing nothing.
- **Battery drain or creepy tracking.** No continuous background location and
  no "Always" location permission in v1.
- **Clutter.** The widget is for a glance. Four lines of trains, not a
  dashboard.

## Decisions Norman made

| # | Decision |
|---|----------|
| 1 | Widgets show times only (e.g. `2 Downtown 3 · 9 · 14 min`), with no leave-by. |
| 2 | Location: saved places with a pinned station, plus GPS nearest station everywhere else. |
| 3 | v1 modes: Subway + PATH. |
| 4 | Personal app first, built clean enough to ship to the App Store later. |
| 5 | Live Activity starts manually ("Track this"). No background location. |
| 6 | Between fetches the widget counts down from the last fetch for up to **10 min**, then shows dimmed clock times (`≈8:51`) until **30 min**, then `--` (R21, 2026-11-22; was `--` at 10 min). The "as of 8:42 AM" timestamp is always visible. |
| 7 | Direction: saved places show only their pinned direction (up to 4 lines). GPS-picked stations show both directions. |
| 8 | **Each widget is set up on its own** (long-press → Edit Widget): **Auto** (saved place if near one, else GPS nearest), **a specific saved place**, or **a specific station + direction**. Default is Auto. |
| 9 | **A saved place pins one station + one direction**, with routes you can uncheck (e.g. Times Sq downtown, keep 1/2/3, hide N/Q/R/W/S/7). Every route at the station is checked by default. |

### Builder-check calls (Claude's, not Norman's)
- **Live Activity freshness:** 10-minute rule (not extended by R21). Set the ActivityKit
  `staleDate` to fetch time + 10 min. When `context.isStale` is true, the
  card shows `--` with the "as of" time. It refreshes whenever the app gets
  foreground or background time. It ends on its own when the tracked train's
  timestamp passes or after 30 min, whichever comes first.
- **Row priority when trains don't fit:** soonest arrival wins across all
  allowed routes and directions, capped at 4 lines (medium/large) or 3
  (small). The circular lock screen widget shows the single soonest train.
- **GPS nearest is mode-agnostic:** subway and PATH stations compete on
  distance. A per-widget setting can limit it to one mode (part of decision 8).

## Settings (added 2026-11-20, Norman picked option C)

Modeled on the reference app's Settings screen (Norman's screenshots). One
Settings screen in the app. Values live in the App Group so widgets read them.
Defaults are listed first.

| # | Setting | Options | Applies to |
|---|---------|---------|-----------|
| 1 | Train label | **Direction** ("Downtown") / Last Stop ("Flatbush Av") | app, widgets, Live Activity |
| 2 | Station display | **One station** / Separate (one card per direction) | app |
| 3 | Favorites first within | slider 200 ft – 1 mi, **800 ft** | Auto widgets, app sort |
| 4 | App color | Dark / Light / **System** | app |
| 5 | Widget color | ~24 swatches, **black** default | widgets |
| 6 | Show ♥ / 📌 in widgets | **Show** / Hide | widgets |
| 7 | Alert status | **On** / Off | app, widgets |
| 9 | Vacation mode | **On** / Off | Auto widgets |
| 10+13 | Time format | **"4m"** / "4" (number only) / "8:46 PM" (clock) | app, widgets |
| 14 | Last updated | **"2m ago"** / "3:45 PM" | app, widgets |
| 15 | Open Maps on station tap | **On** / Off | app |
| 16 | Prefer Google Maps | **Off** (Apple Maps) / On | app |
| 17 | Manage pin order | drag to reorder saved places | app (Saved tab, Auto tie-break) |
| 18 | Manage tabs | show/hide + reorder Nearby / Saved / Search | app |

Rules (Claude's calls — flag any you object to):
- **#1 Last Stop** = the station name of the last stop in that trip's live
  update (verified: 9 trips at 110 St downtown end at Flatbush Av or New Lots
  Av, and one short-turn 3 ends at 34 St-Penn). PATH already uses the headsign.
  If a trip has no later stops, fall back to the direction label.
- **#3 replaces the per-place radius.** Decision 9's per-place radius slider
  goes away; one global slider sets how close you must be for a saved place to
  win. Default 800 ft (≈ the 0.15 mi chosen earlier).
- **#9 Vacation mode:** an Auto widget whose nearest station is over **2 mi**
  away shows "No transit nearby" plus your first pinned place's board, instead of a
  distant station.
- **#10 and #13 merged** into one Time format picker with three options.
- **#17** order = the saved-places list order; it also breaks ties when two
  places both contain you (first in the list wins over closest center).
- Not included (Later): elevator status, hide trains under X min, alerts only
  for my lines. Skipped: Restore Purchases, Contact Me, Change Station Filters.

## Behavior details

### Widget freshness (decision 6)
- Each fetch stores absolute arrival timestamps, not "minutes away".
- The widget timeline makes one entry per minute for 30 minutes after the
  fetch, and each entry recomputes the minutes from those timestamps. Trains
  whose time has passed drop off. It still asks for a reload at 10 minutes.
- When the last fetch is more than 2 minutes old, the times get a subdued
  "estimated" look. From 10 minutes they become dimmed clock times with
  "as of", and from 30 minutes `--` (R21). Data over 10 minutes old never
  says "No trains". The app and the Live Activity still show `--` at 10.
- iOS 17+ interactive ↻ button (App Intent) refetches right away, including
  the GPS lookup.
- iOS limits background widget reloads (roughly every 15 minutes, not
  guaranteed). The design assumes ↻ and the app being open are the main ways
  data gets fresh.

### Location
- Use "When In Use" location permission, plus the widget's location usage
  (`NSWidgetWantsLocation`) so GPS-picked widgets can work.
- Saved place match: within a radius set per place (default 0.15 mi). If the
  location is unknown, fall back to the last saved place used, or the last
  known location.
- Nearest station is straight-line distance first, shown as `0.1 mi` /
  `450 ft`. Walking ETA in the app comes from MapKit. Widgets don't show it.

### Live Activity
- Start it from the app (tap a train line → "Track this") or from a widget
  button.
- Shows the next train on that line and direction counting down
  (`Text(timerInterval:)`), the following 2 trains, the station name, and the
  "as of" time.
- Updates while the app runs in the foreground or background where iOS
  allows. Push updates need a server, which is out of scope. It ends on its
  own after the tracked train leaves, or after 30 min.

### Service alerts
- Subway alerts come from the MTA alerts JSON. Use an allow-list of unplanned
  types only: Delays, Expect Delays, Part Suspended, Suspended. Planned work
  stays off the widget.
- The app shows alerts inline on station cards. Widgets show a small ⚠︎ next
  to the affected line.
- PATH alerts: v1 skips them unless a free feed turns up easily (builder's
  call).

## Data sources (verified reachable 2026-11-19)

- **Subway arrivals:** MTA GTFS-realtime protobuf, no API key.
  `https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/nyct%2Fgtfs` (1-7/S),
  plus `-ace`, `-bdfm`, `-g`, `-jz`, `-nqrw`, `-l`, `-si`. Fetch only the
  feeds for the lines at the stations being shown.
- **Subway stations:** MTA static GTFS `stops.txt`, bundled in the app at
  build time. Parent stop IDs, plus `N`/`S` for platforms. Match station
  names together with the line, because many names are ambiguous ("110 St").
- **Subway alerts:**
  `https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/camsys%2Fsubway-alerts.json`.
- **PATH arrivals:** Port Authority JSON (the one RidePATH uses), no key.
  `https://www.panynj.gov/bin/portauthority/ridepath.json`. It gives a list of
  stations, each with destinations `ToNY`/`ToNJ`, and messages with
  `secondsToArrival`, `headSign`, `lineColor`, and `lastUpdated`. PATH
  station coordinates are bundled as a small hand-made table (13 stations).
- "Uptown"/"Downtown" labels for subway use the N/S direction. For PATH, use
  To NY / To NJ plus the head sign.

## How it gets made (my calls, not Norman's — flag any you object to)

- **Swift + SwiftUI + WidgetKit + ActivityKit**, generated with **XcodeGen**
  `project.yml`. This mirrors Norman's existing
  `~/repos/nyc_gay_bars_phone_app_xcode` (bundle prefix `com.normanhoang`,
  team `DZRPJF9JB6`, Automatic signing).
- **Deployment target iOS 26** to match his other app (Liquid Glass styling
  available). Interactive widgets need iOS 17 and up, so they're covered.
- **swift-protobuf** (via SPM) to decode GTFS-realtime. It's the only
  third-party dependency.
- Targets: the app, a widget extension (widgets + Live Activity), a shared
  `TransitCore` framework (feeds, parsing, station lookup, freshness rules),
  and unit tests.
- The app and widget share saved places and the last fetch through an App
  Group.
- **Tests run against saved fixture files** (one real MTA `.pb`, one alerts
  `.json`, one PATH `.json`), never the live network.
- Building happens on a Mac with Xcode 26. The Pi only holds the repo and
  docs.

## Mockups

`docs/mockups/v1-widgets.html`: home screen (medium nearest-station + small
PATH + small saved place), lock screen (rectangular, circular, Live Activity),
and the app's Nearby list. The mockups predate decisions 6 and 7: they don't
yet show the "estimated" dim state or the single-direction saved place
layout.

## Left to the builder

- Exact widget layouts and visual polish within the mockups' spirit, plus the
  app icon.
- Caching and fetch coalescing, timeouts, retry behavior.
- How station search works (fuzzy match is fine).
- Whether PATH alerts are feasible for free.
- The onboarding flow (location permission + "add your first saved place").
