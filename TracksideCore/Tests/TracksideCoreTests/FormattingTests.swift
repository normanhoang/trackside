import Foundation
import Testing
@testable import TracksideCore

@Suite struct FormattingTests {
    @Test func distanceFeetRoundsToNearest50() {
        #expect(USFormat.distance(meters: 137) == "450 ft")
    }

    @Test func distanceFeetHasMinimumOf50() {
        #expect(USFormat.distance(meters: 30) == "100 ft")
        #expect(USFormat.distance(meters: 1) == "50 ft")
    }

    @Test func distanceSwitchesToMilesAtTenthOfAMile() {
        #expect(USFormat.distance(meters: 161) == "0.1 mi")
        #expect(USFormat.distance(meters: 644) == "0.4 mi")
    }

    @Test func secondsHaveOneDecimal() {
        #expect(USFormat.seconds(1.24) == "1.2 s")
        #expect(USFormat.seconds(8) == "8.0 s")
    }

    @Test func clockIsNewYorkTwelveHour() {
        // 2026-11-19T13:42:00Z is 8:42 AM EST
        let date = Date(timeIntervalSince1970: 1_795_095_720)
        #expect(USFormat.clock(date) == "8:42 AM")
    }

    @Test func minutesFloorsAndNeverNegative() {
        let now = Date(timeIntervalSince1970: 1_795_095_720)
        #expect(USFormat.minutes(until: now.addingTimeInterval(359), now: now) == 5)
        #expect(USFormat.minutes(until: now.addingTimeInterval(-20), now: now) == 0)
    }

    // 2026-11-19T13:42:00Z
    private static let t = ISO8601DateFormatter().date(from: "2026-11-19T13:42:00Z")!

    @Test func trainTimeFormats() {
        let time = Self.t.addingTimeInterval(240)
        #expect(USFormat.trainTime(time, now: Self.t, format: .minutesWithM) == "4m")
        #expect(USFormat.trainTime(time, now: Self.t, format: .numberOnly) == "4")
        #expect(USFormat.trainTime(time, now: Self.t, format: .clock) == "8:46 AM")
    }

    @Test func trainTimePastOrUnderAMinuteReadsZero() {
        for time in [Self.t.addingTimeInterval(-30), Self.t.addingTimeInterval(45)] {
            #expect(USFormat.trainTime(time, now: Self.t, format: .minutesWithM) == "0m")
            #expect(USFormat.trainTime(time, now: Self.t, format: .numberOnly) == "0")
            #expect(USFormat.trainTime(time, now: Self.t, format: .clock) == USFormat.clock(time))
        }
    }

    @Test func updatedFormats() {
        func rel(_ age: TimeInterval) -> String {
            USFormat.updated(fetchedAt: Self.t.addingTimeInterval(-age), now: Self.t, format: .relative)
        }
        #expect(rel(30) == "now")
        #expect(rel(125) == "2m ago")
        #expect(rel(2 * 3600 + 300) == "2h ago")
        #expect(USFormat.updated(fetchedAt: Self.t, now: Self.t.addingTimeInterval(500), format: .exact) == "8:42 AM")
    }

    // MARK: Rail (R2)

    @Test func railTimeWithTrack() {
        let t = ISO8601DateFormatter().date(from: "2026-11-21T18:19:00Z")!
        #expect(USFormat.railTime(t, track: "19") == "1:19 PM · Trk 19")
        #expect(USFormat.railTime(t, track: nil) == "1:19 PM")
        #expect(USFormat.railTime(t, track: "") == "1:19 PM")
    }

    @Test func shortClockNoSuffix() {
        let t = ISO8601DateFormatter().date(from: "2026-11-21T18:19:00Z")!
        #expect(USFormat.shortClock(t) == "1:19")
    }
}
