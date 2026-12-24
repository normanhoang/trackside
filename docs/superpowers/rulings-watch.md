# Apple Watch rulings

Binding for `docs/superpowers/plans/2026-12-20-apple-watch.md`. Where they
differ from the plan's text, these win. Copied from the Pi's SDD ledger
(`.superpowers/` is gitignored, so the Mac clone can't see it).

W1. The sync payload has its own ISO 8601 date coding. The plan's phrase
"matching SharedStore's encoder" is void: SharedStore stays `.secondsSince1970`.
Cost if wrong: none visible to the user; one encoder line.

W2. `sentAt` keeps sub-second precision on the wire. It's encoded as ISO 8601
with fractional seconds, and decoding accepts the form with or without
fractions. Without this, two phone edits in the same second would leave the
watch stale. Cost if wrong: a few lines of custom date coding.

W3. A payload whose `places` key is present but unreadable is rejected whole
(`WatchSyncPayload.decoded(from:)` returns nil and the watch keeps its last
good copy). A missing `places` key still means `[]`. The watch receiver
must call `applySync` only when the decode is non-nil. Cost if wrong: a newer
phone build's places don't reach an older watch build until it's updated.

W4. `BigViewOrder.startIndex` and `index(keeping:previousIndex:in:)` work
on the rows they're given. Callers always pass `BigViewOrder.selectable(rows)`.

W5. Watch location ties: when the stored and cached fixes have the same
time, the stored one wins. Age is `now - at`, and a fix counts only when its
age is under 300 s. A future timestamp counts. Exactly 300 s doesn't.

W6. `WatchFormat.thenLine` with exactly 2 subway times gives "then 12 min".

W7. Big's selection belongs to one station. When the resolved station changes
(walking, a stored fix replaced by the live one, a different place), drop the
selection and start from that station's remembered direction (`startIndex`).

W8. List shows walk time next to the distance ("300 ft · 2 min walk"), as the
spec says. It uses MapKit walking ETA (`MKDirections.calculateETA`), cached
per station for 5 min, on the main actor, the same way as the phone's
`AppModel.walkingETA`. When there's no ETA yet, show the distance only.

W9. With location permission denied, show the "allow Location in Settings"
sentence even if a stored fix under 5 min old exists. Never show a board
from a stored fix while access is denied.

W10. Watch boards say "No trains" only when `freshness.canClaimNoTrains`, the
phone widgets' rule. Big also shows the vacation note ("No transit nearby")
the way List does.

W11. Only the page you're looking at refreshes. The Nearby page fetches (and asks
for GPS) only while it's the visible page and the app is active. The Places
page fetches only while Places is visible with no place open. A sync from the
phone reloads Places only if Places is visible.

W12. Back from an opened place returns to Places, and the Nearby page is
unchanged (the plan's wording). The spec's "returns to the Nearby board" is
superseded.

W13. Walk time shows only when the station is within 1 mi. Beyond that, show the
distance alone and skip the MapKit lookup. (A "6.3 mi · 244 min walk" line is
noise.) Applies to List and to opened places.

W14. The watch widgets follow the app's location rules (the 5-min rule and W9). When
`WatchLocation.choose` gives nil, or access is denied/restricted, the watch provider
returns a no-location entry and doesn't call `WidgetLoader.load`. Rectangular shows
"Open Trackside to find nearby stations"; circular shows "--". It reloads in 15 min.
The shared loader's stored-fix fallback stays as it is, because the phone relies on it.

W15. A live fix never survives the app leaving the foreground. `appLeftForeground()`
clears `live` immediately (not through a flag that a later refresh uses up), and
`WatchLocationService.refresh()` does nothing unless the app is active. A
cancelled refresh loop must not request a fix.

W16. The watch app tells the watch face to update: call `WidgetCenter.shared.reloadAllTimelines()`
after `applySync` returns true, when the app's resolved Auto station changes, and on the
first live fix of each activation.

W17. Both watch targets (app and widget extension) ship a minimal `PrivacyInfo.xcprivacy`
like the phone targets have: tracking false, no collected data, and an empty API list
unless non-DEBUG UserDefaults use is added (then declare CA92.1).
