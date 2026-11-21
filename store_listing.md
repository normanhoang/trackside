# NYC Transit Core — App Store listing and submission guide

Everything needed to get NYC Transit Core from this repo onto the App Store,
in the order to do it. Character counts are checked against Apple's limits.

**Status:** the build side is done. `project.yml` sets the display name,
`ITSAppUsesNonExemptEncryption = false`, a privacy manifest
(`NYCTransit/PrivacyInfo.xcprivacy`) and a location string that names all four
systems. A Release archive exports a signed App Store IPA (Apple Distribution,
`get-task-allow = false`). What's left is the account side (App Store Connect,
hosting, screenshots) plus the MTA licensing question in step 0.

---

## 0. Before you submit: names and trademarks (decide first)

These can get the app rejected (Guideline 5.2, Intellectual Property) or
draw a takedown request later. Settle them before you pay for review time.

1. **MTA route badges.** The MTA treats its logos, maps and symbols,
   including the subway line icons (the colored circles with letters), as
   intellectual property that needs a license. It has a developer licensing
   package, and older posts say the fee is waived for free apps. The app's
   `RouteBadge` draws those circles in MTA colors. Pick one:
   - Request the MTA license through mta.info/developers, then submit. This
     is the safest path.
   - Or change the badges to a look that isn't the MTA's (for example plain
     text route names in a neutral pill). That is a code change.
2. **The name "NYC Transit."** "MTA New York City Transit" is the agency's own
   name. "NYC Transit Core" could read as an official MTA app. Apple rejects
   apps that look like they come from a government agency when they don't.
   The disclaimer below helps. If review pushes back, an alternative is a
   name that doesn't start with the agency's name.
3. **MTA data terms.** Accept the terms at mta.info/developers (the feeds no
   longer need an API key, but the terms still apply: don't change the data,
   and you're responsible for accessibility).
4. **PATH feed.** `ridepath.json` is a public panynj.gov endpoint, but it
   isn't a documented developer API. It's fine to ship, but if it changes,
   PATH times stop until an update ships.
5. **Disclaimer.** The description and support page say the app is
   independent and not affiliated with or endorsed by the MTA or the Port
   Authority. Consider adding the same line in Settings (Apple reviewers look
   inside the app too). That is a small code change and has not been made.

## 1. Account setup (one time)

1. **Apple Developer Program:** team `DZRPJF9JB6` is already enrolled (the
   NYC Gay Bars app ships under it).
2. **App ID:** Xcode's automatic signing already registered
   `com.normanhoang.nyctransit`, `com.normanhoang.nyctransit.widgets` and the
   App Group `group.com.normanhoang.nyctransit` during the export.
3. **Create the app record:** App Store Connect → Apps → **+** → New App.
   - Platform: iOS
   - Name: **NYC Transit Core** (Apple needs the name to be unused; if it's
     taken, the form tells you right away)
   - Primary language: English (U.S.)
   - Bundle ID: `com.normanhoang.nyctransit`
   - SKU: `nyctransitcore-001`
   - User access: Full Access

## 2. Host the privacy policy and support pages

Apple needs a **Privacy Policy URL** and a **Support URL**. Both pages are
ready in `docs/privacy.html` and `docs/support.html`. They use the same
contact email as NYC Gay Bars, and that email becomes public once hosted.

This repo is **private**. GitHub Pages on a private repo needs a paid GitHub
plan, and it would publish everything in `docs/`. Easiest options:

- **Copy the two files** into the NYC Gay Bars Pages site, for example as
  `docs/nyc-transit-core/privacy.html` and `support.html` in that repo, then
  use:
  - `https://normanhoang.github.io/nyc_gay_bars_phone_app_xcode/nyc-transit-core/privacy.html`
  - `https://normanhoang.github.io/nyc_gay_bars_phone_app_xcode/nyc-transit-core/support.html`
- Or create a small public repo with only those two pages and turn on Pages.

Open both URLs in a browser before pasting them into App Store Connect.

## 3. App Information (App Store Connect → App Information)

| Field | Value | Limit |
| --- | --- | --- |
| Name | NYC Transit Core | 30 (16) |
| Subtitle | Live Subway, PATH & LIRR times | 30 (30) |
| Primary category | Navigation | — |
| Secondary category | Travel | — |
| Content rights | No third-party content that needs rights (the data is public feeds; see step 0 for the badges) | — |
| Age rating | 4+ (see step 6) | — |

## 4. Pricing and Availability

- Price: **Free** (no in-app purchases).
- Availability: United States only is the natural choice (NYC-only data).
  All countries also works.

## 5. Version 1.0 page

**Promotional text** (170 max, 114):

```
Subway, PATH, LIRR & Metro-North train times on your Home Screen and Lock Screen. No account, no ads, no tracking.
```

**Description** (4000 max):

```
NYC Transit Core puts live train times where you already look: your Home Screen, your Lock Screen and a Live Activity that counts down to your train.

It covers the NYC Subway, PATH, LIRR and Metro-North, using the agencies' own real-time feeds.

WIDGETS THAT KNOW WHERE YOU ARE
• Auto mode shows your saved place when you're there, or the nearest station
• Or pin a widget to one station, like your morning stop
• Small and medium Home Screen widgets, plus Lock Screen widgets
• Tap ↻ on the widget to refresh

TRACK A TRAIN
• Tap any arrival and choose "Track this"
• A Live Activity counts down on the Lock Screen and in the Dynamic Island

MADE FOR NYC RIDERS
• Uptown / Downtown and "To NY" / "To NJ" labels
• LIRR and Metro-North rows show the departure time and track
• Service alerts flagged right on the board
• Saved places: Home, Work, or anywhere, with the routes you care about
• Times you can trust: older data fades and is marked as an estimate, and stale data shows "--" instead of a wrong time
• Choose which systems to show and which ones Auto widgets use

PRIVATE BY DESIGN
No account, no sign-up, no ads, no analytics. Your location stays on your iPhone and is only used to find the nearest station.

NYC Transit Core is an independent app. It is not affiliated with or endorsed by the MTA or the Port Authority of New York and New Jersey. Always check station signs and announcements.
```

**Keywords** (100 max, 97; don't repeat words from the name, Apple indexes
those already):

```
subway,train times,path,lirr,metro-north,widget,live activity,countdown,commute,arrivals,railroad
```

**Support URL / Marketing URL:** the support URL from step 2; skip Marketing.

**Version / Copyright:** `1.0` (build `1`); `2026 Norman Hoang`.

## 6. Age rating questionnaire

Answer **None / No** to every content question (violence, sexual content,
profanity, alcohol, gambling, horror, medical, contests). Unrestricted web
access: **No**. User-generated content / messaging: **No**. Result: **4+**.

## 7. App Privacy (App Store Connect → App Privacy)

- "Do you or your third-party partners collect data from this app?" → **No,
  we do not collect data.** The label shows **Data Not Collected**.
- Why that's accurate: location is used only on the device (Apple counts data
  as "collected" only when it leaves the device), feed requests carry no
  user data, and there are no analytics or ads SDKs.
- This matches `NYCTransit/PrivacyInfo.xcprivacy` (no collected data types,
  no tracking, UserDefaults reason `CA92.1`). SwiftProtobuf ships its own
  manifest in the bundle.
- Privacy Policy URL: from step 2.

## 8. Screenshots

Required: **6.9" iPhone, 1320 × 2868** portrait (Apple scales it down for
smaller iPhones). Upload 3–10; the first one is the hero. Save them in
`docs/appstore/screenshots/`.

Suggested set:

1. Home Screen with a medium Auto widget and a small station widget (hero)
2. Lock Screen with the rectangular widget and a Live Activity counting down
3. Nearby tab at a busy station (Times Sq, or 110 St)
4. A railroad station (Penn Station LIRR or Grand Central) showing time + track
5. Saved places
6. Settings: Systems and Auto widgets include

How to capture them (Simulator in the background, per `CLAUDE.md`):

```bash
xcrun simctl create "Store 6.9" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max com.apple.CoreSimulator.SimRuntime.iOS-26-5   # prints <UDID>
xcrun simctl boot <UDID>
xcrun simctl status_bar <UDID> override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcodebuild -scheme NYCTransit -destination 'platform=iOS Simulator,id=<UDID>' build
xcrun simctl install <UDID> ~/Library/Developer/Xcode/DerivedData/NYCTransit-*/Build/Products/Debug-iphonesimulator/NYCTransit.app
xcrun simctl location <UDID> set 40.7559,-73.9871                # Times Sq
xcrun simctl launch <UDID> com.normanhoang.nyctransit
xcrun simctl io <UDID> screenshot docs/appstore/screenshots/1-nearby.png
sips -g pixelWidth -g pixelHeight docs/appstore/screenshots/1-nearby.png   # expect 1320 x 2868
```

Widgets and the Live Activity need taps (Edit mode, "Track this"), so add them
by hand in that Simulator, or take those two shots on your iPhone and resize
them to 1320 × 2868. Take them at a busy hour so the boards are full. Don't
show the MTA map or MTA logos in any screenshot.

## 9. App Review Information

- Sign-in required: **No** (leave unchecked).
- Contact: your name, phone and email.
- **Notes for App Review:**

```
No account or sign-in. The app shows live NYC Subway, PATH, LIRR and Metro-North arrival times from the agencies' public real-time feeds.

Location ("While Using the App") is optional and used only on the device to find the nearest station. If you deny it, use the Search tab to pick a station. Outside New York the Nearby tab says no transit is nearby; to see full boards, set the simulator or device location to Times Square (40.7559, -73.9871).

Widgets: touch and hold the Home Screen or Lock Screen → Edit → Add Widget → NYC Transit Core. Edit Widget lets you choose Auto, a saved place, or a station.

Live Activity: in the app, tap any arrival row and choose "Track this". It counts down on the Lock Screen and in the Dynamic Island.

The app is independent and not affiliated with the MTA or the Port Authority of NY & NJ.
```

## 10. Build and upload

Bump `CURRENT_PROJECT_VERSION` in `project.yml` for every upload after the
first (App Store Connect rejects a build number it has seen), then:

```bash
xcodegen generate
xcodebuild -scheme NYCTransit -destination 'generic/platform=iOS' \
  -archivePath build/NYCTransit.xcarchive archive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/NYCTransit.xcarchive \
  -exportPath build/ipa -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
```

`build/` is gitignored. If `build/ExportOptions.plist` is missing, recreate it
as a plist dict with `method=app-store-connect`, `teamID=DZRPJF9JB6`,
`signingStyle=automatic`, `destination=export`.

Upload `build/ipa/NYCTransit.ipa` with the **Transporter** app (drag it in), or
open the archive in Xcode → Window → Organizer → Distribute App → App Store
Connect → Upload. Processing takes 10–30 min; you get an email when the build
is ready.

Encryption: `ITSAppUsesNonExemptEncryption = false` is set (HTTPS only), so
there's no export-compliance question on upload.

## 11. TestFlight (recommended before review)

Once the build is processed: TestFlight → Internal Testing → add yourself →
install from the TestFlight app. Do the walk-out test (the widget's next train
is within 1 min of the platform countdown clock) and track one train with the
Live Activity on a **Release** build. Widget refresh timing differs from
debug builds.

## 12. Submit

- ☐ Step 0 decided (MTA license requested or badges changed)
- ☐ Privacy + support pages hosted and opened in a browser
- ☐ App Information, pricing, description, keywords, promo text pasted
- ☐ Age rating 4+, App Privacy "Data Not Collected"
- ☐ 3–10 screenshots at 1320 × 2868 uploaded
- ☐ Review notes pasted, sign-in unchecked
- ☐ Build 1 attached to version 1.0
- ☐ Release: "Manually release this version" (so you control launch day)
- ☐ **Add for Review** → **Submit to App Review** (typically 24–48 h)

If it's rejected, the reason appears in App Store Connect → App Review.
Answer there or fix and upload a new build number.
