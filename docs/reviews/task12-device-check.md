# Task 12: iPhone check (Norman, about 15 min, mostly waiting)

The code passed review structurally. Only the phone can prove the rest.
Report each result as ✅ or ❌, plus a lock screen screenshot for #2 and #4 if
you can.

1. **Start.** Open the app and go to Home (110 St). Tap the 2 Downtown row, then tap **Track this**. Lock the phone. The card should count down every second.
2. **Stale after 10 min.** Leave the phone locked and don't open the app for 11 minutes. The card should show `--` and "as of h:mm".
3. **Replace.** Unlock, open the app, and Track the 3 Downtown. There should still be only one card, now showing the 3.
4. **Ends at train time.** Lock the phone and wait until after the tracked train's time without opening the app.
   - ✅ The card disappears on its own.
   - ❌ The card stays and shows `--`. Then open the app and confirm it goes away.

If #4 is ❌, that's the known tradeoff. The card ends the next time the app
runs, not exactly at train time. You'd decide whether to accept it or have it
fixed with a scheduled dismissal.
