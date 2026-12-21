# Trackside for Apple Watch — design

Date: 2026-12-20 · Size: project · Mockups: `docs/mockups/watch-v2.html` (+ `.png`)
Builds on: `2026-11-19-nyc-transit-widget-design.md`, `2026-11-21-railroads-design.md`,
`2026-11-25-saved-place-both-directions-design.md`, `docs/superpowers/rulings.md`

## Why

Norman: "The watch can be more convenient at times than the phone if I'm on
the move." The moment is walking toward a station and wanting to know whether
to hurry, without pulling out the phone. He likes the List view (mockup A)
"to get more information from one screen" and also wants the Big view (B),
with a way to use both.

Success: he raises his wrist mid-walk and reads the minutes until his train,
with at most one tap.

## Goals

1. A watchOS app with two views of the same station, **List** and **Big**.
2. **Tapping** the screen flips between them (tapping a List row opens Big on that row). The watch remembers which one
   he used last and opens on it next time (Norman: 1a).
3. **Big** shows one route and direction in large type. It opens on the
   **direction he used last at that station**, and the Digital Crown cycles
   through the other directions/routes (Norman: 2a).
4. A **watch-face presence** in v1: one Smart Stack widget (station + next 2
   trains) and one small round complication (route badge + minutes)
   (Norman: 3a).
5. A **Places** screen you can swipe to, listing his saved places **synced
   from the phone**. Nothing is set up on the watch (Norman: 4a). Tapping a
   place opens it in List/Big.
6. The same numbers as the phone: all logic comes from `TracksideCore`.

## Non-goals (v1)

- Adding, editing or deleting places on the watch (Norman picked 4a, not 4c).
- "Remind me to leave" / any wrist-tap alerts (mockup E's button). My call;
  Norman didn't ask for it.
- Live Activities started from the watch. (The phone's Live Activity already
  shows in the watch Smart Stack through iOS; nothing to build.)
- A watch Settings screen. Settings come from the phone.
- Search on the watch.

## Anti-goals (a failure even if it "works")

- Needing the phone in hand, or nearby, for times to load.
- Watch and phone showing different trains or different stations for the
  same place and location.
- Anything that needs more than one tap to read the next train while walking.
- Showing old times as if they were live.

## The screens

### List (mockup 1)
- Title: "Nearby" (or the place's name when Auto picked a saved place).
- Station name, then distance + walk time in ft/mi (`USFormat`).
- Up to 4 rows: route badge (MTA colors, same as the phone), direction label,
  next time in bold, the one after in gray. Rail rows show clock time + track
  ("8:51 PM · Trk 4"), same as the phone.
- Footer: freshness ("Updated now", dimmed "≈" times when estimated), using the
  phone app's rule (`FreshnessPolicy.state`, not the widget rule).
- Service-alert marker on a row if `showAlerts` is on, same as the phone.

### Big (mockup 2)
- Station name, route badge + direction, then the next time huge ("1 min"),
  then "then 12 · 25 min" in gray. Rail: clock time huge, track under it.
- Page dots on the side show where you are in the crown order.
- Crown order: the board rows in the order List shows them. The starting row is
  the first row whose direction matches the remembered direction for that
  station. With nothing remembered, it starts on the first row.
- **Tapping a List row (Norman: 6a)** opens Big on that exact row, and that
  row's direction becomes the remembered direction. Tapping anywhere that
  isn't a row (header, footer, empty space) just flips List ⇄ Big. A tapped
  row overrides the remembered direction for that open.
- "Remembered direction" also updates when he stops on a row with the crown.
  It's stored per station ID, on the watch only.

### Places (mockup 3)
- Swipe from List/Big (horizontal page) to reach it.
- One card per saved place: icon (if `showPlaceIcons`), name · station, and its
  next train (route, direction, minutes). Rail places show time + track.
- Tap a card to open that place in List/Big (whichever was used last). Going
  back returns to the Nearby (Auto) board.
- No places synced yet: "Add places in Trackside on your iPhone."

### Watch face (mockup 4)
- **Smart Stack widget** (`accessoryRectangular`): station name + distance,
  next 2 rows. Source: plain Auto, same rule as the phone's Auto widget.
- **Round complication** (`accessoryCircular`): route badge + minutes of the
  first row.
- Freshness uses the widget rule (`FreshnessPolicy.widgetState`, R21): "≈8:51"
  clock times from 10 to 30 min old, then expired.
- Rail on the round complication (my call): a short clock time with no track
  ("8:51"), because "8:51 PM · Trk 4" doesn't fit. When the time is stale, it
  shows as "≈8:51", the same as the other widgets.
- Tapping either opens the app.
- They refresh on Apple's schedule, so they can be a few minutes old. That is
  accepted (Norman was told this before picking 3a).

### Which station (all screens)
- Auto resolves exactly as the phone does: `SourceResolver.resolve(.auto(mode: nil))`
  with the synced places and settings. A saved place wins when he's inside it;
  otherwise the nearest station in the effective Auto set. Vacation mode and
  "far from transit" behave as on the phone.
- Location is the watch's own GPS, **When In Use only**. Never Always, never a
  background location mode (same rule as the phone, from `CLAUDE.md`).
- **Before the first fix (Norman: 5a):** use the last known real location if
  it's under 5 min old (the watch's stored `lastKnownLocation`, or Core
  Location's cached fix, whichever is newer). Show a small "near last
  location" label, and switch to the live fix as soon as it arrives. Put the
  5-min rule in core, test-first, so the app and the watch widgets agree.
- No permission, or nothing under 5 min old: List/Big says so ("Locating…")
  and offers Places. Never prefill a made-up location.

## How it gets made

Decided by Norman: nothing beyond the screens above. Everything here is
**my call** unless marked otherwise.

- **Targets:** a watchOS app target and a watchOS widget extension, added to
  the existing `project.yml` (XcodeGen). Embedded in the iPhone app so it
  installs with it. Bundle IDs `com.normanhoang.trackside.watchkitapp` and
  `com.normanhoang.trackside.watchkitapp.widgets`. watchOS 26. Team
  `DZRPJF9JB6`, Automatic signing.
- **Core:** `TracksideCore/Package.swift` gains a watchOS platform. Anything
  that doesn't compile for watchOS gets fixed in core, behind a test, not
  forked.
- **Data:** the watch fetches the MTA/PATH feeds itself with `TransitClient`
  (Wi-Fi, cellular, or the phone's connection). It doesn't route through the
  phone app, so it works when the phone is in a bag.
- **Sync from phone:** App Groups don't cross devices, so the phone sends
  `savedPlaces` + `AppSettings` to the watch with WatchConnectivity
  (`updateApplicationContext`, latest value wins) whenever either changes and
  when the app becomes active. The watch writes them into its own
  `SharedStore` (its own App Group, shared by the watch app and watch widgets).
  The watch keeps the last copy it received, so it works with the phone off.
  The watch reuses the App Group ID `group.com.normanhoang.trackside` (my
  call). Each device gets its own container, so nothing collides, and
  `SharedStore.appGroup()` works unchanged.
- **Sync payload:** a new core type (e.g. `WatchSyncPayload { places, settings,
  sentAt }`). Every key decodes with `decodeIfPresent ?? default`, so an older
  phone build and a newer watch (or the reverse) can't break each other. Pin a
  v1 sample in a decode test.
- **Watch-only state** (last view List/Big, remembered direction per station):
  a small core type in the watch's store, all keys optional on decode.
- **Refresh:** the open app refreshes on `scenePhase == .active` and every
  30–60 s while active (the phone's rule). The watch widgets reuse the same
  load path as the app, not a second copy.
- **Pi vs Mac split** (per the ios-app-development workflow): new core logic
  (sync payload, Big-view row order and starting row, watch state, any watchOS
  compile fixes) is built test-first on the Pi with `swift test`. SwiftUI,
  targets, WatchConnectivity wiring and Simulator checks are Mac tasks Norman
  runs in Claude Code, each committing its build log and screenshots.
  Watch-only behavior (wrist raise, crown feel, refresh on the face) gets a
  device checklist.

## Left to the builder

- Exact type and file names, view structure, and how the horizontal Places
  page is built.
- Whether List/Big is one view with a mode or two views.
- Where on the phone side the sync is triggered from, as long as every place
  or settings change reaches the watch.
- Row count in Big's crown order (all board rows vs a cap).
- Icons and font sizes, within the mockups' look.

## Open risks

- watchOS location fixes can be slow. The first screen must handle "no fix
  yet" well (see Which station).
- watchOS widget refresh budgets are tighter than iOS. Accepted for v1. The
  device checklist records how old the face's times actually get.
