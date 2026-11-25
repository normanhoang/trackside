import Foundation
import SwiftProtobuf

public enum SubwayFeedParser {
    /// Feed route IDs that display as another route (ruling R1).
    private static let routeAliases = ["6X": "6", "7X": "7", "FX": "F", "SS": "SI"]

    /// Arrivals at `stopIDs` (GTFS parent IDs, no N/S suffix) strictly after `now`.
    /// Canceled trips and skipped stops are dropped (ruling R15).
    public static func arrivals(from data: Data, stopIDs: Set<String>, now: Date) throws -> [Arrival] {
        try parse(from: data, stopIDs: stopIDs, now: now).arrivals
    }

    /// `arrivals` plus the feed header's timestamp (nil when the header has none).
    public static func parse(from data: Data, stopIDs: Set<String>, now: Date) throws -> (arrivals: [Arrival], timestamp: Date?) {
        let feed = try TransitRealtime_FeedMessage(serializedBytes: data)
        var result: [Arrival] = []
        for entity in feed.entity where entity.hasTripUpdate {
            let update = entity.tripUpdate
            guard update.trip.scheduleRelationship != .canceled else { continue }
            let rawRoute = update.trip.routeID
            let route = routeAliases[rawRoute] ?? rawRoute
            let lastStop = update.stopTimeUpdate.last.flatMap { stu -> String? in
                guard let c = stu.stopID.last, c == "N" || c == "S" else { return nil }
                return String(stu.stopID.dropLast())
            }
            for stu in update.stopTimeUpdate where stu.scheduleRelationship != .skipped {
                guard let last = stu.stopID.last, last == "N" || last == "S" else { continue }
                let parent = String(stu.stopID.dropLast())
                // A train ending its trip here isn't a departure (as for the railroads).
                guard stopIDs.contains(parent), parent != lastStop else { continue }
                let event = stu.hasArrival && stu.arrival.hasTime ? stu.arrival : stu.departure
                guard event.hasTime else { continue }
                let time = Date(timeIntervalSince1970: TimeInterval(event.time))
                guard time > now else { continue }
                result.append(Arrival(route: route,
                                      direction: last == "N" ? .north : .south,
                                      stopID: parent,
                                      tripID: update.trip.tripID,
                                      headsign: "",
                                      time: time,
                                      lastStopID: lastStop))
            }
        }
        return (merge([result]), headerTime(feed))
    }

    static func headerTime(_ feed: TransitRealtime_FeedMessage) -> Date? {
        feed.header.timestamp > 0 ? Date(timeIntervalSince1970: TimeInterval(feed.header.timestamp)) : nil
    }

    /// Merges lists, keeping one arrival per tripID + stopID + direction, sorted by time.
    public static func merge(_ lists: [[Arrival]]) -> [Arrival] {
        struct Key: Hashable { let trip: String; let stop: String; let direction: Direction }
        var seen = Set<Key>()
        var out: [Arrival] = []
        for a in lists.joined().sorted(by: { $0.time < $1.time }) {
            if seen.insert(Key(trip: a.tripID, stop: a.stopID, direction: a.direction)).inserted {
                out.append(a)
            }
        }
        return out
    }
}
