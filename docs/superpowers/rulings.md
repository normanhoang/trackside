# Controller rulings (binding; later rulings win over the plan text)

R1. Canonical subway route IDs are the GTFS-realtime route IDs. `scripts/build_stations.py` maps the CSV's Daytime Routes: `SIR` -> `SI`; `S` on Line `Lexington - Shuttle` -> `GS`; `S` on Line `Rockaway` -> `H`; any other `S` (Line `Franklin Shuttle`, and D26 Prospect Park) -> `FS`. SubwayFeedParser normalizes feed route IDs for display/filtering: `6X`->`6`, `7X`->`7`, `FX`->`F`, `SS`->`SI`. Verified 2026-11-19: CSV routes = 1-7 A-G J L M N Q R S SIR W Z; feed routes include GS, FS, H, SI, SS, 6X, 7X, FX.
   Consequence for Task 2's test: the 4-row complex-611 fixture's routes are `1 2 3 7 GS N Q R W` (not `... S`).

R2. FeedRouter table (supersedes Task 4's test values where they differ): 1-7, GS -> nyct%2Fgtfs; A C E H -> gtfs-ace; B D F M FS -> gtfs-bdfm; G -> gtfs-g; J Z -> gtfs-jz; N Q R W -> gtfs-nqrw; L -> gtfs-l; SI -> gtfs-si. Task 4 tests become: ["FS","H"] -> {gtfs-bdfm, gtfs-ace}; ["SI"] -> {gtfs-si}; ["1","2","3","7","GS","N","Q","R","W"] -> {gtfs, gtfs-nqrw}. Unknown route IDs are ignored (no URL).

R3. `Station.stopLabels: [String: [String]]` is part of Task 1's Station (not a Task 2 amendment) so Task 1 does not need rework. PATH stations use `stopLabels: [:]`.

R4. `SavedPlace` (Places/SavedPlace.swift) and `CodableLocation` (same file: `public struct CodableLocation: Codable, Hashable, Sendable { public let latitude: Double; public let longitude: Double; public let at: Date }`) are created in Task 5, because SharedStore needs them. Task 7 adds only WidgetSource/SourceResolver and uses them.

R5. PATH routes: a PATH Arrival's `route` is the message `target` code (e.g. "WTC", "33S", "HOB", "JSQ", "NWK"). Each PATH station's `routes` in path_stations.json lists every target that can appear at that station (all targets seen in the fixture for it, plus the line terminals NWK, WTC, HOB, JSQ, 33S that the PATH map serves from that station). Row label for PATH = headsign.

R6. Work happens on branch `feat/v1` in the repo (no separate worktree): the repo is brand new, main holds only docs, nothing else is checked out there. Cost if wrong: none; merge at the end.

R7. Tasks 9-13 need Xcode on the Mac. Norman's MacBook is offline on the tailnet (2026-11-19 18:2x). The controller executes Tasks 1-8 and stops at the Pi milestone, reporting to Norman; Tasks 9-13 run when the Mac is reachable. Cost if wrong: a delay, no rework.

R8. All seats (implementers, reviewers, re-reviews) use claude-sonnet-5-5 via `claude -p` (Norman's standing preference); final whole-branch review uses claude-opus-5-5.

R9. Test framework: Swift Testing (`import Testing`, `@Test`, `#expect`). Tests locate fixtures with `Bundle.module` (test target resources `.copy("Fixtures")`). Linux needs `import FoundationNetworking` behind `#if canImport(FoundationNetworking)`.

R10. TransitClient.refresh for a PATH station: `PathFeedParser` result key ABSENT for the station code => "no data" => treat exactly like a failed fetch (return the stored snapshot unchanged; never save). Key PRESENT with `[]` => a real "no trains" result => save a snapshot with `arrivals: []` and the new fetchedAt. For subway, a successful decode with zero matching arrivals is likewise a real empty result and is saved.

R11. Settings scope (spec "Settings" section, approved 2026-11-20): Task 8b's rule changes SUPERSEDE earlier task behavior where they conflict — global favoritesRadiusMeters replaces SavedPlace.radiusMeters for matching; list order (not nearest center) breaks ties between containing places; Resolution gains .vacation. Update the earlier tests that encode the old rules rather than keeping both behaviors.
Ruling R12: Norman chose option b — Tasks 9-13 implemented by Claude Code on his Mac from docs/MAC_HANDOFF.md prompts; controller reviews each pushed task from the Pi (same reviewer seat). Handoff commit cceddd8.
Ruling R13: widget-side writes to state.json (lastKnownLocation + lastUsedPlaceID) accepted; both are fallbacks. Cost if wrong: one stale fallback after a lost cross-process update.

R14. Rail alerts: the unplanned allow-list adds "Some Delays", "Cancellations", "Delays & Cancellations" (LIRR/MNR wording; verified live 2026-11-21: an active LIRR "Some Delays" was hidden). Subway is unaffected (its feed never uses those strings). Cost if wrong: an occasional rail ⚠︎ for a minor delay.
R15. Canceled trips and skipped stops are dropped in both subway and rail parsers (live LIRR feed carried a CANCELED trip). Cost if wrong: none expected; a canceled train is never a train you can catch.
R16. Railroad design (docs/superpowers/specs/2026-11-21-railroads-design.md) treated as approved: Norman told the controller on 2026-11-21 that he added LIRR + Metro-North and R1 was implemented. Its Status line is updated to say so. Cost if wrong: Norman edits the doc.
R17. Vacation distance for `.auto(mode: m)` is measured against effectiveAutoModes ∪ {m} (the code), not "nearest among the allowed set" (R2 brief wording). Reason: the brief wording would re-create the Task 8b bug (Auto PATH widget in Harlem showing "No transit nearby" next to a subway stop). Cost if wrong: an Auto-PATH-only user far from PATH but near the subway sees a far PATH board instead of the vacation message.
R18. Edit Widget gains "Auto LIRR" (`auto-lirr`) and "Auto Metro-North" (`auto-mnr`), mapping to `.auto(mode: .lirr/.mnr)`. Norman asked for them on 2026-11-21; this supersedes the railroads spec line "No Auto LIRR / Auto Metro-North choices are added". UI-only: SourceResolver already handles any mode (systemOff when the system is off; works even when the system is out of Auto widgets include; vacation per R17). Cost if wrong: two more rows in the picker.
R19. The app is named **Trackside** (Norman, 2026-11-21), replacing "NYC Transit" / "NYC Transit Core" so it does not read as an official MTA app. User-facing name only: CFBundleDisplayName, the widget fallback title, README, CLAUDE.md, store_listing.md and the privacy/support pages. Repo, targets, scheme, bundle IDs and App Group keep the nyctransit names. Dated specs and plans keep the old name as history. Cost if wrong: a later rename of internal IDs.
