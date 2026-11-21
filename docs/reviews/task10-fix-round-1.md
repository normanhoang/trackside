# Task 10 — fix round 1

Reviewer and controller findings on commit 3d42f4f. Fix all four in one
commit, re-run the Mac verify steps, and append their output to
`docs/build-logs/task10.txt` under a `## Fix round 1` heading.

1. **Refresh when the app comes back to the foreground (Important).**
   - **Where:** `NearbyView.swift` around lines 366-368, and `NYCTransitApp.swift` around 236.
   - **Problem:** Location and arrivals refresh only on first appearance, on a task-key change, or on pull-to-refresh.
   - **Why it matters:** When the app is reopened, it shows the old nearest station, and the times fade to `--` after 10 minutes. Norman's main use is opening the app right before he leaves.
   - **Fix:** Observe `scenePhase`. When it becomes `.active`, call `location.refresh()` and re-run the board reload on whatever tab is showing.

2. **Onboarding "Add Home" can start at Times Sq (Important).**
   - **Where:** `NYCTransitApp.swift` around lines 275-289 and 229-231, and `PlaceEditorView.swift` around 474.
   - **Problem:** The alert appears as soon as authorization changes, before the first location fix. With no fix, `PlaceDraft.new` falls back to a hard-coded Midtown coordinate. The denied path shows the alert too.
   - **Fix:** If permission is granted, show "Add Home" only after the first fix arrives, prefilled with that fix. If permission is denied or no fix arrives within 10 s, open the editor with no prefill. The user then picks a station with search and drops the pin by hand. Never prefill a made-up coordinate.

3. **One `SharedStore` per process (Important).**
   - **Where:** `LocationService.swift` around line 65 and `NYCTransitApp.swift` around 143.
   - **Problem:** Each of these creates its own `SharedStore`. Its `NSLock` is per instance, so writes to `lastKnownLocation` and `lastUsedPlaceID` can overwrite each other in `state.json`.
   - **Fix:** Create the store once in `AppModel` and pass `model.store` into `LocationService`.

4. **A location failure is never shown (controller upgrade of a reviewer Minor).**
   - **Where:** `LocationService.swift` around line 96 drops `didFailWithError`, and `NearbyView.swift` around 348 then shows "Finding your location…" forever.
   - **Problem:** The spec's anti-goal is a screen that looks like it's working when it isn't.
   - **Fix:** Publish the error. Nearby then shows "Can't get your location" with a Retry button and a link to Search. Also show it if no fix arrives within 10 s.

Not in scope here (logged for the final review): the slider writes on every tick, the station name looks dimmed when Open Maps is off, the walking-time cache ignores movement, Vacation mode and tab changes don't re-resolve the board, the reorder code is duplicated, and `AppModel` should be `@MainActor` in its own file.
