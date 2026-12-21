import Foundation
import Testing
@testable import TracksideCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func loc(_ secondsAgo: TimeInterval, lat: Double = 40.8) -> CodableLocation {
    CodableLocation(latitude: lat, longitude: -73.95, at: now.addingTimeInterval(-secondsAgo))
}

@Suite struct WatchLocationTests {
    @Test func liveWins() {
        let live = loc(0, lat: 40.81)
        let stored = loc(10, lat: 40.70)
        let chosen = WatchLocation.choose(live: live, stored: stored, cached: nil, now: now)
        #expect(chosen == ChosenLocation(location: live, isLive: true))
    }

    @Test func newestFallback() {
        let stored = loc(60, lat: 40.70)
        let cached = loc(30, lat: 40.75)
        let chosen = WatchLocation.choose(live: nil, stored: stored, cached: cached, now: now)
        #expect(chosen == ChosenLocation(location: cached, isLive: false))
    }

    @Test func exactlyFiveMinutesIsTooOld() {
        #expect(WatchLocation.choose(live: nil, stored: loc(300), cached: nil, now: now) == nil)
    }

    @Test func justUnderFiveMinutes() {
        let stored = loc(299)
        let chosen = WatchLocation.choose(live: nil, stored: stored, cached: nil, now: now)
        #expect(chosen == ChosenLocation(location: stored, isLive: false))
    }

    @Test func futureTimestampCounts() {
        let cached = loc(-20)
        let chosen = WatchLocation.choose(live: nil, stored: nil, cached: cached, now: now)
        #expect(chosen == ChosenLocation(location: cached, isLive: false))
    }

    @Test func nothing() {
        #expect(WatchLocation.choose(live: nil, stored: nil, cached: nil, now: now) == nil)
    }
}
