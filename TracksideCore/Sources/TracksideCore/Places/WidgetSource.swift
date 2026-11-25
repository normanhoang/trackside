import Foundation

public enum WidgetSource: Codable, Hashable, Sendable {
    case auto(mode: Mode?)
    case savedPlace(UUID)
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
    /// An Auto widget narrowed to a system that is off in Settings → Systems.
    case systemOff(Mode)
}

public enum SourceResolver {
    public static func resolve(_ source: WidgetSource, location: CodableLocation?,
                               store: SharedStore, catalog: StationCatalog,
                               settings: AppSettings = AppSettings()) -> Resolution {
        switch source {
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
        if let mode, !settings.enabledModes.contains(mode) { return .systemOff(mode) }
        let allowed: Set<Mode> = mode.map { [$0] } ?? settings.effectiveAutoModes
        // Saved places are explicit choices: any enabled system, narrowed only by a per-widget mode.
        func placeBoard(_ place: SavedPlace, _ loc: CodableLocation?) -> ResolvedBoard? {
            guard let b = board(for: place, location: loc, catalog: catalog),
                  settings.enabledModes.contains(b.station.mode),
                  mode == nil || b.station.mode == mode else { return nil }
            return b
        }
        let places = store.savedPlaces
        if let loc = location ?? store.lastKnownLocation {
            // Containing places in list order; the global radius replaces the per-place one.
            for place in places
            where StationCatalog.haversine(loc.latitude, loc.longitude, place.latitude, place.longitude)
                <= settings.favoritesRadiusMeters {
                if let board = placeBoard(place, loc) {
                    store.lastUsedPlaceID = place.id
                    return .board(board)
                }
            }
            // Vacation = far from every system Auto includes, not just the requested one.
            if settings.vacationMode,
               let any = catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                         modes: settings.effectiveAutoModes.union(allowed), limit: 1).first,
               any.meters > AppSettings.vacationThresholdMeters {
                let fallback = places.first.flatMap { board(for: $0, location: loc, catalog: catalog) }
                return .vacation(fallback: fallback)
            }
            if let nearest = catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                             modes: allowed, limit: 1).first {
                return .board(ResolvedBoard(station: nearest.station, direction: nil, allowedRoutes: nil,
                                            place: nil, meters: nearest.meters))
            }
        }
        if let id = store.lastUsedPlaceID,
           let place = places.first(where: { $0.id == id }),
           let board = placeBoard(place, nil) {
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
        // A direction with no departures (a terminal's "Last Stop") falls back to the one that has them.
        let wanted = [Direction.north, .south].first(where: place.directions.contains) ?? .north   // Task 2 replaces
        let direction = station.directions.contains(wanted) ? wanted : station.directions[0]
        let departing = Set(station.routes(toward: direction))
        // PATH arrivals carry the feed's own ToNY/ToNJ label, so its routes aren't narrowed by direction:
        // a train the feed lists this way still shows even if the 33S/WTC rule doesn't expect it.
        var shown = Set(station.mode == .path ? station.routes : Array(departing)).subtracting(place.hidden(direction))
        if shown.isDisjoint(with: departing) { shown.formUnion(departing) }   // never hide every route
        return ResolvedBoard(station: station, direction: direction, allowedRoutes: shown,
                             place: place, meters: meters)
    }
}
