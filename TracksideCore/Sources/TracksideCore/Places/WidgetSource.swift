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
    /// A saved place's checked routes per direction it shows; nil = no per-direction filter (Auto boards).
    public let routesByDirection: [Direction: Set<String>]?

    public init(station: Station, direction: Direction?, allowedRoutes: Set<String>?,
                place: SavedPlace?, meters: Double?, routesByDirection: [Direction: Set<String>]? = nil) {
        self.station = station
        self.direction = direction
        self.allowedRoutes = allowedRoutes
        self.place = place
        self.meters = meters
        self.routesByDirection = routesByDirection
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
        // Only directions with departures count (a terminal's "Last Stop" doesn't); none left = all of them.
        let wanted = place.directions.intersection(station.directions)
        let on = station.directions.filter { wanted.isEmpty || wanted.contains($0) }
        let hidden: (Direction) -> Set<String> = { wanted.isEmpty ? [] : place.hidden($0) }
        // PATH arrivals carry the feed's own ToNY/ToNJ label, so its routes aren't narrowed by direction:
        // a train the feed lists this way still shows even if the 33S/WTC rule doesn't expect it.
        func base(_ d: Direction) -> Set<String> {
            Set(station.mode == .path ? station.routes : station.routes(toward: d))
        }
        var shown: [Direction: Set<String>] = [:]
        for d in on {
            let routes = base(d).subtracting(hidden(d))
            // A direction is on while one of the routes the editor lists for it is checked.
            if !routes.isDisjoint(with: station.routes(toward: d)) { shown[d] = routes }
        }
        if shown.isEmpty {   // never hide every route
            for d in on { shown[d] = base(d).subtracting(hidden(d)).union(station.routes(toward: d)) }
        }
        return ResolvedBoard(station: station, direction: shown.count == 1 ? shown.keys.first : nil,
                             allowedRoutes: shown.values.reduce(into: Set<String>()) { $0.formUnion($1) },
                             place: place, meters: meters, routesByDirection: shown)
    }
}
