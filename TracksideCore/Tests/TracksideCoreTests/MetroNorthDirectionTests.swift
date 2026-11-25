import Foundation
import Testing
@testable import TracksideCore

/// Metro-North "To the city" (north): the trip ends at Grand Central, or ends closer to it than it started,
/// so branch shuttles to Bridgeport, South Norwalk or Stamford count as heading to the city.
@Suite struct MetroNorthDirectionTests {
    private func feed(route: String, stops: [String]) throws -> Data {
        var trip = TransitRealtime_TripDescriptor()
        trip.tripID = "t-\(stops.joined(separator: "-"))"
        trip.routeID = route
        var tu = TransitRealtime_TripUpdate()
        tu.trip = trip
        tu.stopTimeUpdate = stops.enumerated().map { i, stop in
            var e = TransitRealtime_TripUpdate.StopTimeEvent()
            e.time = Int64(4_000_000_000 + i * 600)
            var stu = TransitRealtime_TripUpdate.StopTimeUpdate()
            stu.stopID = stop
            stu.departure = e
            return stu
        }
        var entity = TransitRealtime_FeedEntity()
        entity.id = trip.tripID
        entity.tripUpdate = tu
        var f = TransitRealtime_FeedMessage()
        f.header.gtfsRealtimeVersion = "2.0"
        f.entity = [entity]
        return try f.serializedData()
    }

    private func direction(route: String, stops: [String], at stop: String) throws -> Direction? {
        try RailFeedParser.arrivals(from: feed(route: route, stops: stops), mode: .mnr,
                                    stopIDs: [stop], now: Date(timeIntervalSince1970: 0)).first?.direction
    }

    @Test func waterburyShuttleToBridgeportIsTowardTheCity() throws {
        #expect(try direction(route: "6", stops: ["172", "140"], at: "172") == .north)
        #expect(try direction(route: "6", stops: ["140", "172"], at: "140") == .south)
    }

    @Test func danburyShuttleToSouthNorwalkIsTowardTheCity() throws {
        #expect(try direction(route: "5", stops: ["165", "131"], at: "165") == .north)
    }

    @Test func grandCentralTripsKeepTheirDirection() throws {
        #expect(try direction(route: "3", stops: ["124", "1"], at: "124") == .north)
        #expect(try direction(route: "3", stops: ["1", "124"], at: "1") == .south)
    }
}
