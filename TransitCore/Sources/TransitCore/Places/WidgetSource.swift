import Foundation

public enum WidgetSource: Codable, Hashable, Sendable {
    case auto(mode: Mode?)
    case savedPlace(UUID)
    case station(id: String, direction: Direction?)
}

public struct ResolvedBoard: Sendable {
    public let station: Station
    public let direction: Direction?
    public let allowedRoutes: Set<String>?
    public let place: SavedPlace?
    public let meters: Double?

    public init(station: Station, direction: Direction?, allowedRoutes: Set<String>?,
                place: SavedPlace?, meters: Double?) {
        self.station = station
        self.direction = direction
        self.allowedRoutes = allowedRoutes
        self.place = place
        self.meters = meters
    }
}

public enum Resolution: Sendable {
    case board(ResolvedBoard)
    case vacation(fallback: ResolvedBoard?)
    case needsSetup
}

public enum SourceResolver {
    public static func resolve(_ source: WidgetSource, location: CodableLocation?,
                               store: SharedStore, catalog: StationCatalog,
                               settings: AppSettings = AppSettings()) -> Resolution {
        switch source {
        case .station(let id, let direction):
            guard let station = catalog.station(id: id) else { return .needsSetup }
            return .board(ResolvedBoard(station: station, direction: direction, allowedRoutes: nil,
                                        place: nil, meters: nil))
        case .savedPlace(let id):
            guard let place = store.savedPlaces.first(where: { $0.id == id }),
                  let board = board(for: place, location: location, catalog: catalog)
            else { return .needsSetup }
            return .board(board)
        case .auto(let mode):
            return resolveAuto(mode: mode, location: location, store: store, catalog: catalog,
                               settings: settings)
        }
    }

    private static func resolveAuto(mode: Mode?, location: CodableLocation?,
                                    store: SharedStore, catalog: StationCatalog,
                                    settings: AppSettings) -> Resolution {
        let places = store.savedPlaces
        if let loc = location ?? store.lastKnownLocation {
            // Containing places in list order; the global radius replaces the per-place one.
            for place in places
            where StationCatalog.haversine(loc.latitude, loc.longitude, place.latitude, place.longitude)
                <= settings.favoritesRadiusMeters {
                if let board = board(for: place, location: loc, catalog: catalog),
                   mode == nil || board.station.mode == mode {
                    store.lastUsedPlaceID = place.id
                    return .board(board)
                }
            }
            // Vacation = far from transit of any mode, not just the requested one.
            if settings.vacationMode,
               let any = catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                         mode: nil, limit: 1).first,
               any.meters > AppSettings.vacationThresholdMeters {
                let fallback = places.first.flatMap { board(for: $0, location: loc, catalog: catalog) }
                return .vacation(fallback: fallback)
            }
            if let nearest = catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                             mode: mode, limit: 1).first {
                return .board(ResolvedBoard(station: nearest.station, direction: nil, allowedRoutes: nil,
                                            place: nil, meters: nearest.meters))
            }
        }
        if let id = store.lastUsedPlaceID,
           let place = places.first(where: { $0.id == id }),
           let board = board(for: place, location: nil, catalog: catalog),
           mode == nil || board.station.mode == mode {
            return .board(board)
        }
        return .needsSetup
    }

    private static func board(for place: SavedPlace, location: CodableLocation?,
                              catalog: StationCatalog) -> ResolvedBoard? {
        guard let station = catalog.station(id: place.stationID) else { return nil }
        let meters = location.map {
            StationCatalog.haversine($0.latitude, $0.longitude, place.latitude, place.longitude)
        }
        return ResolvedBoard(station: station, direction: place.direction,
                             allowedRoutes: Set(station.routes).subtracting(place.hiddenRoutes),
                             place: place, meters: meters)
    }
}
