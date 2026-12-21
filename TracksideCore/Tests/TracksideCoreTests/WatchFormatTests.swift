import Foundation
import Testing
@testable import TracksideCore

// 2026-12-20T22:00:00Z is 5:00 PM in New York.
private let now = ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z")!

private func row(_ times: [Date], tracks: [String?] = []) -> BoardRow {
    BoardRow(route: "1", direction: .north, label: "Uptown", times: times,
             hasAlert: false, colorHex: nil, tracks: tracks)
}

private func at(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }

// 2026-12-21T01:51:00Z is 8:51 PM in New York.
private let railTime = ISO8601DateFormatter().date(from: "2026-12-21T01:51:00Z")!

@Suite struct WatchFormatTests {
    @Test func subwayBig() {
        let big = WatchFormat.bigTime(row([at(90)]), isRail: false, now: now)
        #expect(big.value == "1")
        #expect(big.unit == "min")
    }

    @Test func railBig() {
        let big = WatchFormat.bigTime(row([railTime]), isRail: true, now: now)
        #expect(big.value == "8:51")
        #expect(big.unit == "PM")
    }

    @Test func bigTimeEmpty() {
        let big = WatchFormat.bigTime(row([]), isRail: false, now: now)
        #expect(big.value == "--")
        #expect(big.unit == "")
    }

    @Test func thenLineSubway() {
        let r = row([at(90), at(12 * 60), at(25 * 60)])
        #expect(WatchFormat.thenLine(r, isRail: false, now: now) == "then 12 · 25 min")
    }

    @Test func thenLineTwoTimes() {
        let r = row([at(90), at(12 * 60)])
        #expect(WatchFormat.thenLine(r, isRail: false, now: now) == "then 12 min")
    }

    @Test func thenLineSingleTimeIsNil() {
        #expect(WatchFormat.thenLine(row([at(90)]), isRail: false, now: now) == nil)
        #expect(WatchFormat.thenLine(row([]), isRail: false, now: now) == nil)
    }

    @Test func railThenLineTrack() {
        #expect(WatchFormat.thenLine(row([railTime], tracks: ["4"]), isRail: true, now: now) == "Track 4")
        #expect(WatchFormat.thenLine(row([railTime], tracks: [nil]), isRail: true, now: now) == nil)
        #expect(WatchFormat.thenLine(row([railTime], tracks: [""]), isRail: true, now: now) == nil)
        #expect(WatchFormat.thenLine(row([railTime]), isRail: true, now: now) == nil)
    }

    @Test func circularSubway() {
        #expect(WatchFormat.circular(row([at(4 * 60)]), isRail: false, freshness: .live, now: now) == "4m")
    }

    @Test func circularRail() {
        #expect(WatchFormat.circular(row([railTime]), isRail: true, freshness: .live, now: now) == "8:51")
        #expect(WatchFormat.circular(row([railTime]), isRail: true, freshness: .estimated, now: now) == "≈8:51")
    }

    @Test func circularEstimated() {
        #expect(WatchFormat.circular(row([at(4 * 60)]), isRail: false, freshness: .estimated, now: now) == "≈4m")
    }

    @Test func circularClockOnly() {
        let r = row([at(4 * 60)])
        #expect(WatchFormat.circular(r, isRail: false, freshness: .clockOnly, now: now)
                == "≈" + USFormat.shortClock(at(4 * 60)))
        #expect(WatchFormat.circular(r, isRail: false, freshness: .clockOnly, now: now) == "≈5:04")
    }

    @Test func circularExpired() {
        #expect(WatchFormat.circular(row([at(4 * 60)]), isRail: false, freshness: .expired, now: now) == "--")
        #expect(WatchFormat.circular(row([railTime]), isRail: true, freshness: .expired, now: now) == "--")
        #expect(WatchFormat.circular(row([]), isRail: false, freshness: .live, now: now) == "--")
    }

    @Test func labelOnlyWhenNotLive() {
        let fix = CodableLocation(latitude: 40.8, longitude: -73.95, at: now)
        #expect(WatchFormat.locationLabel(ChosenLocation(location: fix, isLive: true)) == nil)
        #expect(WatchFormat.locationLabel(ChosenLocation(location: fix, isLive: false)) == "near last location")
    }
}
