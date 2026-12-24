# Apple Watch device check (watch Task 8)

Build installed on Norman's iPhone 15 on 2026-12-23 (`devicectl install` succeeded). Mark each item ✅ or ❌
and add a note. The task stays open until this list comes back.

## From the plan

1. ☐ The watch app installs with the iPhone app. (The Mac couldn't confirm it: the watch refused the
   devicectl connection. Check Trackside is on the watch, or install it from the Watch app → Available Apps.)
2. ☐ A place added on the phone appears on the watch within 1 min with the phone app open.
3. ☐ With the phone in airplane mode and the watch on Wi-Fi/cellular, times still load.
4. ☐ First wrist raise mid-walk shows "near last location", then switches.
5. ☐ Tap a row → Big on that train; the crown cycles; reopening starts on that direction.
6. ☐ The Smart Stack/complication age seen over 1 hr of normal wear (note the oldest): ____
7. ☐ Rail station shows clock + track in List/Big and "8:51" on the complication.

## Device-only behavior

8. ☐ The crown steps through the rows in Big (page dots follow).
9. ☐ Tapping empty space (header, footer) flips List ⇄ Big, while tapping a List row opens Big on that row.
10. ☐ "near last location" appears before the first fix, then disappears when the live fix lands.
11. ☐ Swiping sideways moves between Nearby and Places; Nearby is unchanged when you come back.
12. ☐ The "Places" button on "Locating…" (and on the "Allow Location" screen) opens Places.
13. ☐ A refresh doesn't change the remembered direction: stop the crown on a row, leave Big open 2+ min,
    reopen the app → Big starts on the row you chose.

## Things the Mac couldn't do (need taps)

14. ☐ Smart Stack: long-press the watch face → Smart Stack → Edit → + → Trackside → the rectangular widget
    shows the station + distance and 2 rows. Please screenshot it (watch: side button + crown) and send it
    for `docs/screenshots/watch-task8-stack.png`.
15. ☐ Round complication: edit a face with a circular slot → Trackside → badge + "4m" (rail "8:51").
16. ☐ Tapping either one opens the app.
17. ☐ iPhone widgets look and behave as before (`task11-home-live.png` layout); the loader moved into
    `Shared/WidgetLoader.swift`.
