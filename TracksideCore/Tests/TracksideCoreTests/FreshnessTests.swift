import Testing
import Foundation
@testable import TracksideCore

struct FreshnessTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func under120SecondsIsLive() {
        #expect(FreshnessPolicy.state(fetchedAt: t0, now: t0.addingTimeInterval(119)) == .live)
    }

    @Test func at120SecondsIsEstimated() {
        #expect(FreshnessPolicy.state(fetchedAt: t0, now: t0.addingTimeInterval(120)) == .estimated)
    }

    @Test func at599SecondsIsEstimated() {
        #expect(FreshnessPolicy.state(fetchedAt: t0, now: t0.addingTimeInterval(599)) == .estimated)
    }

    @Test func at600SecondsIsExpired() {
        #expect(FreshnessPolicy.state(fetchedAt: t0, now: t0.addingTimeInterval(600)) == .expired)
    }

    @Test func clockSkewFutureFetchIsLive() {
        #expect(FreshnessPolicy.state(fetchedAt: t0.addingTimeInterval(30), now: t0) == .live)
    }

    @Test func timelineDatesAreElevenMinuteSteps() {
        let dates = FreshnessPolicy.timelineDates(fetchedAt: t0)
        #expect(dates.count == 11)
        #expect(dates.first == t0)
        #expect(dates[1] == t0.addingTimeInterval(60))
        #expect(dates.last == t0.addingTimeInterval(600))
    }
}
