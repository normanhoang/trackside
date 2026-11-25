# Streamline Settings — design (short)

Status: approved by Norman, 2026-11-24.

## Intent

Make the app simpler. Settings has options Norman doesn't use or doesn't find
clear. Lock each one to today's default and remove the choice, everywhere in
the code and the docs.

## Goals

Remove these settings and keep their current default behavior:

| Setting | Keeps |
|---|---|
| Train label | Direction ("Downtown") |
| Both directions | One card |
| Time format | Minutes ("4m") |
| Last updated | Relative ("Updated 2m ago") |
| Maps (Open Maps on tap, Prefer Google Maps) | Tapping a station opens Apple Maps with walking directions |
| Organize → Manage tabs | Fixed tabs: Nearby, Saved, Search |

Remove the 📌 widget source: picking a raw station in Edit Widget. A widget can
now only be Auto (including Auto Subway, PATH, LIRR and Metro-North) or a ♥ saved
place. A widget already set to a 📌 station shows Auto.

Search's empty-state text becomes one generic line, "Search any station by name.",
in place of the subway/PATH and railroad variants.

## Non-goals

- No change to the other Settings rows: Systems, Auto widgets include, App color, Widget
  color, Favorites first within, Show ➤ / ♥ in widgets, Vacation mode, Show service alerts,
  Saved places order and Widget activity.
- No change to rail's clock times and track display, or to the R21 widget time windows.
  Rail rows draw their own clock times (the builder confirms they never read Time format).

## Anti-goals

- Saved places, the remaining settings or placed widgets must not reset. Old
  settings files that still carry the removed keys must load cleanly.
- A former 📌 widget must not show "needs setup" or an error.

## Approaches

- **A. Remove from TracksideCore too (chosen by Norman).** Delete `TrainLabel`,
  `StationDisplay`, `TimeFormat`, `UpdatedFormat` and `AppTab`, the `openMapsOnTap`,
  `preferGoogleMaps` and `tabs` fields, and `WidgetSource.station`. Then remove the
  code that depended on them: last-stop labels, per-direction cards, number and clock
  formats for subway and PATH, "as of" exact times, tab reordering and the Google Maps
  path. This meets "no references" and makes the code smaller.
- **B. UI only.** Hide the rows and keep the core fields fixed to their defaults.
  Rejected: dead code stays, and anyone who had already picked a non-default value
  would be stuck on it.

## Decisions

- Old settings JSON: unknown keys are ignored (the decoder reads per key). A test
  covers a file with every removed key.
- Old 📌 widgets: `SourceEntity.from(id:)` returns nil for `station.*` IDs, and a nil
  parameter already means Auto. Any `WidgetSource` decoded from an old `station`
  form also resolves as `.auto(mode: nil)`.
- Settings label becomes "Show ➤ / ♥ in widgets". The footer drops the 📌 sentence.
- Core changes follow the CLAUDE.md rule: update or delete the tests that encode
  removed options first, add migration tests that fail first, then change the code.
- Docs: update README, `docs/privacy.html` (Apple Maps only, new "Last updated"
  date), `store_listing.md` (drop "pin a widget to one station" and any other
  removed option) and add ruling R22 to `rulings.md`. Dated specs, plans and
  reviews stay as history.

## Left to the builder

- Exact deletions inside `BoardBuilder`, `USFormat` and the widget views, as long
  as subway and PATH output stays the same as today's defaults.
- Whether `USFormat.trainTime` and `USFormat.updated` keep a format parameter for
  rail's internal clock use or split into separately named functions.
- Verify in the Simulator: Settings shows none of the removed rows, Search
  shows the new text, and app cards look the same as before. Build logs go to
  `docs/build-logs/`.
