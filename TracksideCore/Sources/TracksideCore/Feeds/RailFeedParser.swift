import Foundation
import SwiftProtobuf

/// LIRR and Metro-North GTFS-realtime: departures at a station's stops, one per train.
public enum RailFeedParser {
    /// Grand Central's Metro-North stop_id: trips ending there run toward the city.
    static let mnrGrandCentral = "1"

    /// Metro-North stop coordinates, for trips that don't reach Grand Central.
    private static let mnrStops: [String: (lat: Double, lon: Double)] = Dictionary(
        StationCatalog.bundled.stations.filter { $0.mode == .mnr }
            .flatMap { s in s.stopIDs.map { ($0, (lat: s.latitude, lon: s.longitude)) } },
        uniquingKeysWith: { a, _ in a })

    /// Toward the city: the trip ends at Grand Central, or ends closer to it than it starts
    /// (branch shuttles to Bridgeport, South Norwalk or Stamford). Unknown stops: Grand Central only.
    static func mnrTowardCity(firstStop: String, lastStop: String) -> Bool {
        if lastStop == mnrGrandCentral { return true }
        guard let gct = mnrStops[mnrGrandCentral], let first = mnrStops[firstStop],
              let last = mnrStops[lastStop] else { return false }
        func toGCT(_ p: (lat: Double, lon: Double)) -> Double {
            StationCatalog.haversine(p.lat, p.lon, gct.lat, gct.lon)
        }
        return toGCT(last) < toGCT(first)
    }

    /// Departures at `stopIDs` strictly after `now`, sorted by time. Drops stops marked
    /// "Departed", canceled trips, skipped stops, trips that end at the stop, and trips whose
    /// route isn't in `RailLines`.
    public static func arrivals(from data: Data, mode: Mode, stopIDs: Set<String>, now: Date) throws -> [Arrival] {
        try parse(from: data, mode: mode, stopIDs: stopIDs, now: now).arrivals
    }

    /// `arrivals` plus the feed header's timestamp (nil when the header has none).
    public static func parse(from data: Data, mode: Mode, stopIDs: Set<String>,
                             now: Date) throws -> (arrivals: [Arrival], timestamp: Date?) {
        let feed = try TransitRealtime_FeedMessage(serializedBytes: data)
        var result: [Arrival] = []
        for entity in feed.entity where entity.hasTripUpdate {
            let update = entity.tripUpdate
            guard update.trip.scheduleRelationship != .canceled,
                  let line = RailLines.line(mode: mode, routeID: update.trip.routeID),
                  let lastStop = update.stopTimeUpdate.last?.stopID else { continue }
            let direction: Direction = switch mode {
            case .mnr: mnrTowardCity(firstStop: update.stopTimeUpdate[0].stopID, lastStop: lastStop) ? .north : .south
            default: update.trip.hasDirectionID && update.trip.directionID == 1 ? .north : .south
            }
            for stu in update.stopTimeUpdate where stopIDs.contains(stu.stopID) && stu.stopID != lastStop
                && stu.scheduleRelationship != .skipped {
                let event = stu.hasDeparture && stu.departure.hasTime ? stu.departure : stu.arrival
                guard event.hasTime else { continue }
                let time = Date(timeIntervalSince1970: TimeInterval(event.time))
                guard time > now else { continue }
                let ext = MtaRailroadExtension(unknownFields: stu.unknownFields.data)
                guard ext.status != "Departed" else { continue }
                result.append(Arrival(route: line.code, direction: direction, stopID: stu.stopID,
                                      tripID: update.trip.tripID, headsign: "", time: time,
                                      colorHex: line.colorHex, lastStopID: lastStop, track: ext.track))
            }
        }
        return (SubwayFeedParser.merge([result]), SubwayFeedParser.headerTime(feed))
    }
}

/// The MTA railroad extension on StopTimeUpdate (field 1005): 1 = track, 2 = train status.
/// Read from the message's unknown fields, so no extra proto needs vendoring.
struct MtaRailroadExtension {
    var track: String?
    var status: String?

    init(unknownFields: Data) {
        let bytes = [UInt8](unknownFields)
        guard let ext = Self.fields(bytes)[1005]?.first else { return }
        let sub = Self.fields(ext)
        track = sub[1]?.first.flatMap { String(bytes: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
        status = sub[2]?.first.flatMap { String(bytes: $0, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Length-delimited fields by number; other wire types are skipped. Stops at malformed input.
    private static func fields(_ b: [UInt8]) -> [Int: [[UInt8]]] {
        var out: [Int: [[UInt8]]] = [:]
        var i = 0
        func varint() -> UInt64? {
            var result: UInt64 = 0, shift: UInt64 = 0
            while i < b.count, shift < 64 {
                let byte = b[i]; i += 1
                result |= UInt64(byte & 0x7F) << shift
                if byte < 0x80 { return result }
                shift += 7
            }
            return nil
        }
        while i < b.count {
            guard let key = varint() else { break }
            let field = Int(key >> 3)
            switch key & 7 {
            case 0: guard varint() != nil else { return out }
            case 1: i += 8
            case 5: i += 4
            case 2:
                guard let n = varint(), n <= UInt64(b.count - i) else { return out }
                out[field, default: []].append(Array(b[i..<(i + Int(n))]))
                i += Int(n)
            default: return out
            }
        }
        return out
    }
}
