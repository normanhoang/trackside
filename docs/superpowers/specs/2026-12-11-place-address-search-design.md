# Place address search: design

**Status:** waiting for Norman's approval. **Size:** small change.

## Why

A saved place's pin is what Auto checks: the widget shows a place when you are within Favorites first within of
its pin. Today the pin starts wherever the phone is and you drag the map to fix it. Work NY and Work NJ were
pinned at home that way, so Auto never used them at work (fixed in 1977bbb for the station side). Norman wants to
type an address instead of dragging.

## What it does

- The place editor's Location section gets a search field above the map: "Search address or place".
- As you type, up to 5 suggestions show under the field: addresses and businesses, each with a title and a
  subtitle (e.g. "30 Hudson St" / "Jersey City, NJ"). They come from Apple's search, biased to the NYC area.
- Tapping a suggestion looks up its spot, moves the pin and the map there, clears the field and hides the list.
  The pin can still be dragged afterwards.
- **Station follows the pin (my call, proposed when the approaches were laid out):** if the place has no
  station, or its station is farther from the new pin than Favorites first within (the `PlacePin` rule), the
  station becomes the nearest one to the pin, with every enabled system included, as a new place's default
  pick works today. A station near the address stays, along with its route and direction choices.
- No suggestions, or the lookup fails (e.g. offline): one line in the list, "No matches", and the pin stays.
- Works the same for a new place and for editing one.

## Approaches

- **A. Search with suggestions (chosen):** `MKLocalSearchCompleter` for suggestions, then `MKLocalSearch` on the
  tapped one. Shows the right spot before saving and finds businesses; a bit more UI.
- **B. Type a full address, then tap Find:** `CLGeocoder`, a single guess. Simpler, but typos and vague addresses
  fail without warning, and business names don't work.

## Constraints

- No server and no API key: only Apple's MapKit. No new permissions; location stays When In Use.
- US formatting rules are unchanged (nothing here shows distances or times).
- The station rule goes in TracksideCore with tests first, next to `PlacePin`. The search UI is app-only.

## Non-goals

- The address text isn't saved; the place still stores only a coordinate.
- No reverse lookup that shows the pin's address.
- No change to how Auto picks places.

## Left to the builder

- How the field and list fit in the form, the debounce, and the completer's region and result types.
- The core function's name and signature for "station after the pin moves".
- Verification: the core tests, plus a phone build. Typing in the editor needs taps, so Norman checks it on the
  phone.
