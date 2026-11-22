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

    // MARK: R21: widgets show clock times from 10 to 30 min

    @Test func widgetMatchesTheAppUnderTenMinutes() {
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(119)) == .live)
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(120)) == .estimated)
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(599)) == .estimated)
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0.addingTimeInterval(30), now: t0) == .live)
    }

    @Test func widgetIsClockOnlyFromTenToThirtyMinutes() {
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(600)) == .clockOnly)
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(1799)) == .clockOnly)
    }

    @Test func widgetExpiresAtThirtyMinutes() {
        #expect(FreshnessPolicy.widgetState(fetchedAt: t0, now: t0.addingTimeInterval(1800)) == .expired)
    }

    @Test func appStillExpiresAtTenMinutes() {
        #expect(FreshnessPolicy.state(fetchedAt: t0, now: t0.addingTimeInterval(1200)) == .expired)
    }

    @Test func approximateStatesAreEstimatedAndClockOnly() {
        #expect(!Freshness.live.isApproximate)
        #expect(Freshness.estimated.isApproximate)
        #expect(Freshness.clockOnly.isApproximate)
        #expect(!Freshness.expired.isApproximate)
    }

    /// Past 10 min, an empty board means the data ran out, not that no trains run.
    @Test func oldDataCannotClaimNoTrains() {
        #expect(Freshness.live.canClaimNoTrains)
        #expect(Freshness.estimated.canClaimNoTrains)
        #expect(!Freshness.clockOnly.canClaimNoTrains)
        #expect(!Freshness.expired.canClaimNoTrains)
    }

    @Test func timelineDatesRunEveryMinuteToThirty() {
        let dates = FreshnessPolicy.timelineDates(fetchedAt: t0)
        #expect(dates.count == 31)
        #expect(dates.first == t0)
        #expect(dates[1] == t0.addingTimeInterval(60))
        #expect(dates.last == t0.addingTimeInterval(1800))
    }
}
