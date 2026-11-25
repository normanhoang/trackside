import Foundation

public struct CodableLocation: Codable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let at: Date

    public init(latitude: Double, longitude: Double, at: Date) {
        self.latitude = latitude
        self.longitude = longitude
        self.at = at
    }
}

public struct SavedPlace: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double          // default 0.15 mi
    public var stationID: String
    /// Directions shown on the place's board; never empty (both by default).
    public var directions: Set<Direction>
    /// Routes hidden in each direction; all routes on by default.
    public var hiddenNorth: Set<String>
    public var hiddenSouth: Set<String>

    public init(id: UUID = UUID(), name: String, latitude: Double, longitude: Double,
                radiusMeters: Double = 241.4, stationID: String,
                directions: Set<Direction> = [.north, .south],
                hiddenNorth: Set<String> = [], hiddenSouth: Set<String> = []) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = radiusMeters
        self.stationID = stationID
        self.directions = directions.isEmpty ? [.north, .south] : directions
        self.hiddenNorth = hiddenNorth
        self.hiddenSouth = hiddenSouth
    }

    /// A one-direction place: the form saved before places could show both directions.
    public init(id: UUID = UUID(), name: String, latitude: Double, longitude: Double,
                radiusMeters: Double = 241.4, stationID: String, direction: Direction,
                hiddenRoutes: Set<String> = []) {
        self.init(id: id, name: name, latitude: latitude, longitude: longitude, radiusMeters: radiusMeters,
                  stationID: stationID, directions: [direction],
                  hiddenNorth: direction == .north ? hiddenRoutes : [],
                  hiddenSouth: direction == .south ? hiddenRoutes : [])
    }

    public func hidden(_ d: Direction) -> Set<String> { d == .north ? hiddenNorth : hiddenSouth }

    public mutating func setHidden(_ routes: Set<String>, for d: Direction) {
        if d == .north { hiddenNorth = routes } else { hiddenSouth = routes }
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, latitude, longitude, radiusMeters, stationID, directions, hiddenNorth, hiddenSouth
        case direction, hiddenRoutes   // legacy, read only
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(UUID.self, forKey: .id)
        let name = try c.decode(String.self, forKey: .name)
        let lat = try c.decode(Double.self, forKey: .latitude)
        let lon = try c.decode(Double.self, forKey: .longitude)
        let radius = try c.decode(Double.self, forKey: .radiusMeters)
        let station = try c.decode(String.self, forKey: .stationID)
        if let directions = try c.decodeIfPresent(Set<Direction>.self, forKey: .directions) {
            self.init(id: id, name: name, latitude: lat, longitude: lon, radiusMeters: radius, stationID: station,
                      directions: directions,
                      hiddenNorth: try c.decodeIfPresent(Set<String>.self, forKey: .hiddenNorth) ?? [],
                      hiddenSouth: try c.decodeIfPresent(Set<String>.self, forKey: .hiddenSouth) ?? [])
        } else {
            self.init(id: id, name: name, latitude: lat, longitude: lon, radiusMeters: radius, stationID: station,
                      direction: try c.decode(Direction.self, forKey: .direction),
                      hiddenRoutes: try c.decodeIfPresent(Set<String>.self, forKey: .hiddenRoutes) ?? [])
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(latitude, forKey: .latitude)
        try c.encode(longitude, forKey: .longitude)
        try c.encode(radiusMeters, forKey: .radiusMeters)
        try c.encode(stationID, forKey: .stationID)
        try c.encode(directions.map(\.rawValue).sorted(), forKey: .directions)
        try c.encode(hiddenNorth.sorted(), forKey: .hiddenNorth)
        try c.encode(hiddenSouth.sorted(), forKey: .hiddenSouth)
    }
}
