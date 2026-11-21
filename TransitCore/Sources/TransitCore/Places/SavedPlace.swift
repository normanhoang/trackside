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
    public var direction: Direction
    public var hiddenRoutes: Set<String>     // all routes on by default

    public init(id: UUID = UUID(), name: String, latitude: Double, longitude: Double,
                radiusMeters: Double = 241.4, stationID: String, direction: Direction,
                hiddenRoutes: Set<String> = []) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = radiusMeters
        self.stationID = stationID
        self.direction = direction
        self.hiddenRoutes = hiddenRoutes
    }
}
