import Foundation
import Testing
@testable import TransitCore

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
}
