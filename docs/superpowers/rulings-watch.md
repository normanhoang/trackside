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
