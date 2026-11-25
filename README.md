# Trackside

An iPhone app with home screen widgets, lock screen widgets and a Live
Activity that shows live arrival times for a saved place or the nearest
station (GPS). It is a personal app first, built so it can go to the App Store
later.

There is no server and no API key. The phone reads the public MTA and PATH
feeds directly. Distances are in ft/mi and times use a 12-hour clock.

## Systems

| System | Feed | Rows show |
| --- | --- | --- |
| MTA Subway | MTA GTFS-realtime (8 feeds by line group) + subway alerts | minutes |
| PATH | PANYNJ `ridepath.json` | minutes |
| LIRR | MTA `lirr/gtfs-lirr` + LIRR alerts | clock time + track ("8:51 PM · Trk 4") |
| Metro-North | MTA `mnr/gtfs-mnr` + Metro-North alerts | clock time + track |

Two settings control which systems show up:

- **Systems:** four switches, all on by default; at least one must stay on. A
  system that is off is hidden from Nearby, Search, the Nearby/Search filter
  and plain Auto. Things you picked on purpose keep working: a saved place and
  a running Live Activity. An "Auto Subway" / "Auto PATH" / "Auto LIRR" /
  "Auto Metro-North" widget whose system is off shows "Turn on MTA Subway in
  Settings" (or PATH, LIRR, Metro-North).
- **Auto widgets include:** four switches, one global choice for every Auto
  widget. Default: Subway and PATH on, LIRR and Metro-North off. A system that
  is off in Systems is greyed out here and excluded. The effective Auto set is
  Auto include ∩ Systems; if that is empty, Auto uses every enabled system and
  Settings says so in a footer.

On Nearby and Search, **"All"** shows every system that is on in Systems;
"Auto widgets include" affects only Auto widgets (ruling R26).

Plain **Auto** picks the nearest station among the effective Auto set. A saved
place still wins when you're near it, for any enabled system. **Vacation
mode** ("far from transit") is measured against the same Auto set.

## Layout

- `TracksideCore/` — local Swift package with all the logic: feeds, station
  catalogs, board rows, freshness, saved places, settings, US formatting.
  Runs anywhere Swift runs, including the Pi.
- `Trackside/` — the app target.
- `TracksideWidgets/` — widget extension (widgets plus Live Activity).
- `Shared/` — files compiled into both targets.
- `project.yml` — XcodeGen spec. The `.xcodeproj` is generated and gitignored;
  never hand-edit it.
- `scripts/` — station JSON generators and their tests.

IDs: bundle `com.normanhoang.trackside`, widgets
`com.normanhoang.trackside.widgets`, App Group
`group.com.normanhoang.trackside`, team `DZRPJF9JB6`, iOS 26, iPhone only.

## Commands

### Pi (or any machine with Swift)

```bash
cd TracksideCore && swift test          # core tests
python3 -m unittest scripts/test_build_stations.py
```

### Mac

```bash
brew install xcodegen                 # once
xcodegen generate                     # after adding/removing files
xcodebuild -scheme Trackside \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' build
```

Device install (find the UDID with `xcrun devicectl list devices`):

```bash
xcodebuild -scheme Trackside -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -allowProvisioningUpdates DEVELOPMENT_TEAM=DZRPJF9JB6 CODE_SIGN_STYLE=Automatic build
xcrun devicectl device install app --device <DEVICE_UDID> <built>.app   # retry once; first attempt often fails "connection interrupted"
xcrun devicectl device process launch --device <DEVICE_UDID> com.normanhoang.trackside   # fails if phone is locked
```

`<built>.app` is under
`~/Library/Developer/Xcode/DerivedData/Trackside-*/Build/Products/Debug-iphoneos/Trackside.app`.

Run the Simulator in the background (`xcrun simctl boot`, `install`,
`launch`, `location set`, `io <UDID> screenshot`) rather than opening its
window.

## Refreshing fixtures

The core tests read captured feeds from
`TracksideCore/Tests/TracksideCoreTests/Fixtures/`. `CAPTURED.txt` records when
each file was fetched. To refresh one, download it from the URL the app uses
(see `FeedRouter.swift`), for example:

```bash
cd TracksideCore/Tests/TracksideCoreTests/Fixtures
B=https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds
curl -sf "$B/nyct%2Fgtfs"              -o nyct_gtfs.pb
curl -sf "$B/nyct%2Fgtfs-ace"          -o nyct_gtfs_ace.pb
curl -sf "$B/camsys%2Fsubway-alerts.json" -o subway_alerts.json
curl -sf "$B/lirr%2Fgtfs-lirr"         -o lirr_gtfs.pb
curl -sf "$B/mnr%2Fgtfs-mnr"           -o mnr_gtfs.pb
curl -sf "$B/camsys%2Flirr-alerts.json" -o lirr_alerts.json
curl -sf "$B/camsys%2Fmnr-alerts.json"  -o mnr_alerts.json
curl -sf https://www.panynj.gov/bin/portauthority/ridepath.json -o ridepath.json
date -u +%Y-%m-%dT%H:%M:%SZ            # write this next to each file in CAPTURED.txt
```

Tests pin "now" to the capture time and assert on real trips, so after a
refresh update the captured-at constants in the tests and the expected values,
then run `swift test`.

## Regenerating stations

```bash
python3 scripts/build_stations.py       # subway, from data.ny.gov (station complexes)
python3 scripts/build_rail_stations.py  # LIRR + Metro-North, from MTA static GTFS
```

Both download their source when no local file is given and write JSON into
`TracksideCore/Sources/TracksideCore/Resources/`. PATH stations
(`path_stations.json`) are maintained by hand. Run `swift test` afterwards.

## To check on the phone

The final review wave (`fix: final review wave`) passes the tests and builds,
but these items were never seen working on a real iPhone. They may need fixing
after testing on the phone.

**Not yet seen working**
- **App refreshes every 45 s:** leave the app open on Nearby for a minute or
  two. The times should update without pulling down.
- **Widget refresh updates the Live Activity:** start a Live Activity, let the
  widget refresh (or tap ↻), and check that the Live Activity's times change.
- **PATH times (C1):** at a PATH platform, compare the shown time with when the
  train actually arrives. The tests only use the saved feed sample.

**Side effects to watch**
- **One stale PATH message ages the whole station.** A station's data age is
  its oldest message's `lastUpdated`. If one message stops updating, the
  station shows as estimated or expired while its other trains are current.
  Possible fix: ignore messages older than a few minutes when working out the
  age.
- **Extra PATH download after ↻.** The widget reuses data under 30 s old, but
  PATH data is often 30 s–2 min old when it arrives, so the widget may download
  again right after ↻.
- **PATH Live Activities go stale sooner.** They count age from the same data
  time, so they can reach the 10-minute stale point up to about 2 minutes
  earlier than before.
- **Widgets don't share downloads.** The widget creates a new `TransitClient`
  on each refresh, so its feed cache starts empty every time. Fix: keep one
  shared client in `WidgetStore`.
- **Widget privacy manifest declares UserDefaults.** The widget doesn't use
  UserDefaults. It does no harm, but the entry could be removed.

## Docs

`docs/superpowers/` holds the design history: specs, task-by-task plans and
the controller's rulings, in the order they were decided.

- Design spec: `docs/superpowers/specs/2026-11-19-nyc-transit-widget-design.md`
- Railroads spec (LIRR + Metro-North):
  `docs/superpowers/specs/2026-11-21-railroads-design.md`
- Plans: `docs/superpowers/plans/2026-11-19-nyc-transit-widget-v1.md` and
  `docs/superpowers/plans/2026-11-21-railroads.md`
- Rulings (binding; they override plan text where they differ):
  `docs/superpowers/rulings.md`
- Mac handoff (how each Mac task is run and reviewed): `docs/MAC_HANDOFF.md`
- Mockups: `docs/mockups/v1-widgets.html`
- Build evidence per task: `docs/build-logs/`; screenshots:
  `docs/screenshots/`; review notes: `docs/reviews/`
- Working rules for Claude Code: `CLAUDE.md`
