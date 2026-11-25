import Foundation

public enum Mode: String, Codable, Sendable, CaseIterable {
    case subway, path, lirr, mnr

    /// LIRR and Metro-North: departures with clock times and tracks.
    public var isRail: Bool { self == .lirr || self == .mnr }

    public var displayName: String {
        switch self {
        case .subway: "MTA Subway"
        case .path: "PATH"
        case .lirr: "LIRR"
        case .mnr: "Metro-North"
        }
    }
}

/// PATH: north = ToNY, south = ToNJ.
public enum Direction: String, Codable, Sendable { case north = "N", south = "S" }

public struct Station: Codable, Hashable, Sendable, Identifiable {
    public let id: String            // subway: "complex-611"; PATH: "path-CHR"
    public let name: String
    public let mode: Mode
    public let stopIDs: [String]     // subway GTFS parent IDs; PATH: [station code]
    public let routes: [String]      // daytime routes, e.g. ["1","2","3"]; PATH line keys
    public let latitude: Double
    public let longitude: Double
    public let northLabel: String    // "Uptown" / "To NY"
    public let southLabel: String    // "Downtown" / "To NJ"
    public let stopLabels: [String: [String]]   // PATH stations use [:]
    /// Routes with trains leaving toward north / south (from MTA GTFS, scripts/build_direction_routes.py).
    /// Absent means every route. A line's terminal leaves it out of the direction it ends in.
    public let northRoutes: [String]?
    public let southRoutes: [String]?

    public init(id: String, name: String, mode: Mode, stopIDs: [String], routes: [String],
                latitude: Double, longitude: Double, northLabel: String, southLabel: String,
                stopLabels: [String: [String]] = [:], northRoutes: [String]? = nil, southRoutes: [String]? = nil) {
        self.id = id
        self.name = name
        self.mode = mode
        self.stopIDs = stopIDs
        self.routes = routes
        self.latitude = latitude
        self.longitude = longitude
        self.northLabel = northLabel
        self.southLabel = southLabel
        self.stopLabels = stopLabels
        self.northRoutes = northRoutes
        self.southRoutes = southRoutes
    }

    /// PATH line keys name the destination: 33S and WTC trains go to NY, the rest to NJ.
    private static let pathToNY: Set<String> = ["33S", "WTC"]

    /// Routes with trains leaving this station toward `direction`, in `routes` order.
    public func routes(toward direction: Direction) -> [String] {
        if mode == .path {
            return routes.filter { Self.pathToNY.contains($0) == (direction == .north) }
        }
        guard let list = direction == .north ? northRoutes : southRoutes else { return routes }
        return routes.filter(list.contains)
    }

    /// Directions with departures; both when the data has none (never empty).
    public var directions: [Direction] {
        let some = [Direction.north, .south].filter { !routes(toward: $0).isEmpty }
        return some.isEmpty ? [.north, .south] : some
    }
}

public struct Arrival: Codable, Hashable, Sendable {
    public let route: String
    public let direction: Direction
    public let stopID: String
    public let tripID: String
    public let headsign: String
    public let time: Date
    public let colorHex: String?     // PATH lineColor
    public let lastStopID: String?   // subway/rail: trip's final stop (parent ID); nil for PATH / old snapshots
    public let track: String?        // rail only, from the MTA extension; nil when unknown

    public init(route: String, direction: Direction, stopID: String, tripID: String,
                headsign: String, time: Date, colorHex: String? = nil, lastStopID: String? = nil,
                track: String? = nil) {
        self.route = route
        self.direction = direction
        self.stopID = stopID
        self.tripID = tripID
        self.headsign = headsign
        self.time = time
        self.colorHex = colorHex
        self.lastStopID = lastStopID
        self.track = track
    }

    private enum CodingKeys: String, CodingKey {
        case route, direction, stopID, tripID, headsign, time, colorHex, lastStopID, track
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        route = try c.decode(String.self, forKey: .route)
        direction = try c.decode(Direction.self, forKey: .direction)
        stopID = try c.decode(String.self, forKey: .stopID)
        tripID = try c.decode(String.self, forKey: .tripID)
        headsign = try c.decode(String.self, forKey: .headsign)
        time = try c.decode(Date.self, forKey: .time)
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
        lastStopID = try c.decodeIfPresent(String.self, forKey: .lastStopID)
        track = try c.decodeIfPresent(String.self, forKey: .track)
    }
}

public struct ServiceAlert: Codable, Hashable, Sendable {
    public let id: String
    public let type: String
    public let header: String
    public let routes: Set<String>

    public init(id: String, type: String, header: String, routes: Set<String>) {
        self.id = id
        self.type = type
        self.header = header
        self.routes = routes
    }
}
