# Final review: fix wave (one Claude session on the Mac)

These come from the whole-branch review (Opus) of `cff9afc..a4efa05`. The
controller confirmed C1 on the live PATH feed on 2026-11-21. Fix everything
below in one session. Write a failing test first for every TransitCore change.
Then run `swift test`, the Simulator build and the device build/install, and
write their last 15 lines to `docs/build-logs/final-fix.txt`. Commit
`fix: final review wave` and push `feat/v1`.

## Must fix

**C1. PATH times are shown 1–2 minutes later than the trains come.**

The code computes `PathFeedParser.swift:37` arrival as `fetchedAt + secondsToArrival`.
But each PATH message's countdown is measured from that message's own
`lastUpdated` time, not from when we downloaded the file.

Live check, 20:20Z:
- The `lastUpdated` values were 28–118 s old when we downloaded the file.
- A JSQ→33S train was at the platform by about 20:20:43Z.
- `lastUpdated + seconds` put it at 20:20:00Z, which is close.
- The current code put it at 20:21:48Z, more than a minute late.

Fix:
- Parse `lastUpdated`. It's ISO 8601 with 6 fractional digits and an offset, e.g. `2026-11-19T18:06:27.981959-05:00`, and `ISO8601DateFormatter` won't accept 6 digits, so parse it yourself.
- Set arrival = `lastUpdated + secondsToArrival`. Fall back to `fetchedAt` if `lastUpdated` won't parse.
- Set the saved PATH snapshot's `fetchedAt` to the oldest `lastUpdated` used, capped at now. Then the 2 min / 10 min freshness rules measure how old the data is, not when we downloaded it.
- Tests:
  - Parse the fixture's timestamp format.
  - CHR's first train in `ridepath.json` = its `lastUpdated` + its seconds, not capture time + seconds.
  - An unparseable `lastUpdated` falls back to `fetchedAt`.
  - Snapshot `fetchedAt` = the oldest `lastUpdated`.

## Should fix

**I1. Subway and rail freshness ignores the feed's own timestamp.**
- **Where:** `TransitClient.swift` saves `fetchedAt = now`.
- **Fix:** set `fetchedAt = min(now, header.timestamp)`. When several feeds are merged, use the oldest header.
- **Test:** a synthetic feed whose header is 5 min old gives a snapshot that is `.estimated`, not `.live`.

**I2. Each station downloads the 1.15 MB subway alerts file, skipping `FeedCache`.**
- **Problem:** one Nearby pull downloads about 10 MB. Alerts also wait until arrivals finish (up to 8 s).
- **Fix:** send the subway feeds and the alerts through the same `FeedCache` rail already uses, and start the alerts fetch at the same time as the arrivals (`async let`).
- **Also:** one bad entity in the alerts file shouldn't throw away the whole alerts decode. Skip that entity.
- **Test:** refreshing 3 subway stations on the same line through one client fetches the alerts URL once and the line feed once.

**I3. Nothing refreshes while the app sits open, and widget refreshes don't reach the Live Activity.**
- **App:** while `scenePhase == .active`, refresh the visible stations every 45 s.
- **Widget:** in `TransitProvider.timeline`, after `TransitClient.refresh`, call `LiveActivityController.update(with:)` for that station.

**I5. Cheap App Store prep.**
- Add `PrivacyInfo.xcprivacy` to both targets: no tracking, no collected data, and the UserDefaults required-reason API with reason `CA92.1`.
- Add `ITSAppUsesNonExemptEncryption: false` to both Info plists.
- Change the location prompt to "Finds the nearest subway, PATH or railroad station to show live train times." in both plists and `project.yml`.

## Small items the triage marked "fix now"

- **T11:** the widget writes `lastKnownLocation` only when its fix is newer (`at`) than the stored one.
- **R4:** `TrainActivityAttributes` must decode attributes saved before `isRail` existed. Use a custom `init(from:)` with `decodeIfPresent(...) ?? false`.
- **README:** use `python3 -m unittest scripts/test_build_stations.py`. The current command runs no tests.
- **Search:** the empty-state and placeholder text shouldn't promise railroad stations when the filter hides them. Say "Subway and PATH stations" unless LIRR or Metro-North is in the active filter.
- **SavedPlace:** add a test that decodes a pinned v1 `places.json` sample, so future fields need a tolerant decoder.

## Not in this wave (logged)

Metro-North trips that end short of Grand Central get the wrong direction.
Live Activities are keyed by route+direction across stations. The app can
hold an older in-memory snapshot than the store has. Pin station IDs with a
test. `build_rail_stations.py` has no tests. The other deferred minors were
triaged "no".
