# Trackside — App Store listing and submission guide

Everything needed to get Trackside from this repo onto the App Store,
in the order to do it. Character counts are checked against Apple's limits.

**Status:** the build side is done. `project.yml` sets the display name,
`ITSAppUsesNonExemptEncryption = false`, a privacy manifest
(`Trackside/PrivacyInfo.xcprivacy`) and a location string that names all four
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
2. **The name.** The app was renamed from "NYC Transit" to **Trackside** so it
   doesn't read as an official MTA app ("MTA New York City Transit" is the
   agency's own name). Keep agency names out of the app name; naming the
   systems in the subtitle and description is fine.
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
   `com.normanhoang.trackside`, `com.normanhoang.trackside.widgets` and the
   App Group `group.com.normanhoang.trackside` during the export.
3. **Create the app record:** App Store Connect → Apps → **+** → New App.
   - Platform: iOS
   - Name: **Trackside Transit** ("Trackside" alone was taken. Apple needs the name to be unused; if it's
     taken, the form tells you right away)
   - Primary language: English (U.S.)
   - Bundle ID: `com.normanhoang.trackside`
   - SKU: `trackside-001`
   - User access: Full Access

## 2. Host the privacy policy and support pages

Apple needs a **Privacy Policy URL** and a **Support URL**. Both pages are
ready in `docs/privacy.html` and `docs/support.html`. They use the same
contact email as NYC Gay Bars, and that email becomes public once hosted.

This repo is public, and GitHub Pages serves `docs/` from `master`. Use:

- `https://normanhoang.github.io/trackside/privacy.html`
- `https://normanhoang.github.io/trackside/support.html`

Open both URLs in a browser before pasting them into App Store Connect.

## 3. App Information (App Store Connect → App Information)

| Field | Value | Limit |
| --- | --- | --- |
| Name | Trackside Transit | 30 (17) |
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
Trackside puts live train times where you already look: your Home Screen, your Lock Screen and a Live Activity that counts down to your train.

It covers the NYC Subway, PATH, LIRR and Metro-North, using the agencies' own real-time feeds.

WIDGETS THAT KNOW WHERE YOU ARE
• Auto mode shows your saved place when you're there, or the nearest station
• Or set a widget to one saved place, like your morning stop
• Small, medium and large Home Screen widgets, plus Lock Screen widgets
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

Trackside is an independent app. It is not affiliated with or endorsed by the MTA or the Port Authority of New York and New Jersey. Always check station signs and announcements.
```

**What's New in This Version** (version 1.1, 4000 max):

```
• Nearest Two: a new large widget with your closest station on top and the next closest below. One ↻ refreshes both.
• Auto (2nd closest): a widget option that shows the nearest station with different trains from your closest one.
• Search an address to place a saved place, instead of dragging the map.
• Picking a station far from a place's pin now moves the pin to that station.
• Clearer widget messages when a widget needs setup.
```

**Keywords** (100 max, 92; don't repeat words from the name, Apple indexes
those already):

```
subway,train times,nyc,path,lirr,metro-north,widget,live activity,countdown,commute,arrivals
```

**Support URL / Marketing URL:** the support URL from step 2; skip Marketing.

**Version / Copyright:** `1.1` (build `2`); `2026 Norman Hoang`. (1.0 was build `1`.)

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
- This matches `Trackside/PrivacyInfo.xcprivacy` (no collected data types,
  no tracking, UserDefaults reason `CA92.1`). SwiftProtobuf ships its own
  manifest in the bundle.
- Privacy Policy URL: from step 2.

## 8. Screenshots

Upload to the **iPhone 6.1" or 6.3" Display** section at **1206 × 2622** portrait
(that slot also takes 1179 × 2556; other sizes fail). Upload 3–10; the first one is the
hero. Save them in `docs/appstore/screenshots/`.

Suggested set:

1. Home Screen with a large Auto widget and a small saved-place widget (hero)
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
xcodebuild -scheme Trackside -destination 'platform=iOS Simulator,id=<UDID>' build
xcrun simctl install <UDID> ~/Library/Developer/Xcode/DerivedData/Trackside-*/Build/Products/Debug-iphonesimulator/Trackside.app
xcrun simctl location <UDID> set 40.7559,-73.9871                # Times Sq
xcrun simctl launch <UDID> com.normanhoang.trackside
xcrun simctl io <UDID> screenshot docs/appstore/screenshots/1-nearby.png
sips -g pixelWidth -g pixelHeight docs/appstore/screenshots/1-nearby.png   # 1320 x 2868 from the Pro Max
sips --resampleHeight 2622 docs/appstore/screenshots/1-nearby.png          # then 1207 x 2622
sips -c 2622 1206 docs/appstore/screenshots/1-nearby.png                   # trim to 1206 x 2622
```

Widgets and the Live Activity need taps (Edit mode, "Track this"), so add them
by hand in that Simulator, or take those two shots on your iPhone and resize
them to 1206 × 2622. Take them at a busy hour so the boards are full. Don't
show the MTA map or MTA logos in any screenshot.

## 9. App Review Information

- Sign-in required: **No** (leave unchecked).
- Contact: your name, phone and email.
- **Notes for App Review:**

```
No account or sign-in. The app shows live NYC Subway, PATH, LIRR and Metro-North arrival times from the agencies' public real-time feeds.

Location ("While Using the App") is optional and used only on the device to find the nearest station. If you deny it, use the Search tab to pick a station. Outside New York the Nearby tab still lists the nearest New York stations, which may be far away; to see nearby boards, set the simulator or device location to Times Square (40.7559, -73.9871).

Widgets: touch and hold the Home Screen or Lock Screen → Edit → Add Widget → Trackside. Edit Widget lets you choose Auto (or Auto Subway, PATH, LIRR or Metro-North) or a saved place.

Live Activity: in the app, tap any arrival row and choose "Track this". It counts down on the Lock Screen and in the Dynamic Island.

The app is independent and not affiliated with the MTA or the Port Authority of NY & NJ.
```

## 10. Build and upload

Bump `CURRENT_PROJECT_VERSION` in `project.yml` for every upload after the
first (App Store Connect rejects a build number it has seen), then:

```bash
xcodegen generate
xcodebuild -scheme Trackside -destination 'generic/platform=iOS' \
  -archivePath build/Trackside.xcarchive archive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/Trackside.xcarchive \
  -exportPath build/ipa -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
```

`build/` is gitignored. If `build/ExportOptions.plist` is missing, recreate it
as a plist dict with `method=app-store-connect`, `teamID=DZRPJF9JB6`,
`signingStyle=automatic`, `destination=export`.

Upload `build/ipa/Trackside.ipa` with the **Transporter** app (drag it in), or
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
- ☐ 3–10 screenshots at 1206 × 2622 uploaded
- ☐ Review notes pasted, sign-in unchecked
- ☐ Build 1 attached to version 1.0
- ☐ Release: "Manually release this version" (so you control launch day)
- ☐ **Add for Review** → **Submit to App Review** (typically 24–48 h)

If it's rejected, the reason appears in App Store Connect → App Review.
Answer there or fix and upload a new build number.
