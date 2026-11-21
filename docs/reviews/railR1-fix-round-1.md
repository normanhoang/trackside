# Rail R1: fix round 1

These are the review findings for commit 4463b9f. The controller confirmed
items 1 and 2 against the live feeds on 2026-11-21 at 2:40 PM. Fix all four
in one commit. Re-run `swift test` plus the Simulator build, and append both
outputs to `docs/build-logs/rail1.txt` under a `## Fix round 1` heading.

1. **Drop canceled trains (Important, live-confirmed).**
   - **Problem:** `RailFeedParser.swift` ignores `trip.schedule_relationship`. The live LIRR feed had 1 `CANCELED` trip out of 123, and the app showed it as a normal departure. The spec's anti-goal is showing a train that won't come.
   - **Fix:** skip trips whose `schedule_relationship == .canceled`, and skip any `stop_time_update` whose `schedule_relationship == .skipped`. Do the same in `SubwayFeedParser` for consistency.
   - **Tests:** build a synthetic `FeedMessage` with one CANCELED trip and one trip that SKIPs the requested stop. Assert that neither appears, and that a normal trip still does.

2. **Rail alerts never show (Important, live-confirmed; ruling R14).**
   - **Problem:** LIRR and Metro-North use different `alert_type` strings. At check time an active LIRR alert of type "Some Delays" existed and was filtered out.
   - **Fix:** extend the unplanned allow-list in `AlertsParser` to add `Some Delays`, `Cancellations` and `Delays & Cancellations`, keeping `Delays`, `Expect Delays`, `Part Suspended` and `Suspended`. Planned, Schedule, Notice and Extra Service types stay excluded.

3. **The alerts mapping test passes without checking anything (Important, reviewer).**
   - **Problem:** `railAlertsMapToBranchCodes` gets `[]` from the fixture, and `allSatisfy` on an empty array is true. The test also builds the map by hand.
   - **Fix:** feed it a synthetic alerts JSON with an active "Some Delays" alert informing LIRR `route_id` "12" and one unmapped route ID. Use `RailLines.routeMap(for: .lirr)`. Assert the result is exactly `{"CTZ"}` and that the unmapped ID is dropped.

4. **The stop-ID collision test skips BoardBuilder (Important, reviewer; plan-mandated wording, ruling: fix it).**
   - **Problem:** `railLastStopNamesStayWithinMode` uses a test-local helper. Reverting the fix in `BoardBuilder.swift` would leave it green.
   - **Fix:** build an `.mnr` StationSnapshot and run `BoardBuilder.rows(..., label: .lastStop, catalog: .bundled)`. Assert the label is "Grand Central". Do the same for LIRR route "1" and assert the label is not "Albertson".

Not in scope here (logged for the final review): RailLines and the station script duplicate the route-code tables; FeedCache stamps hits with a new `fetchedAt`; there's no rail empty-board or garbage-feed test.
