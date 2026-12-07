import Foundation

public enum WidgetSource: Codable, Hashable, Sendable {
    case auto(mode: Mode?)
    /// The nearest station that isn't plain Auto's station; saved places only affect plain Auto.
    case autoSecond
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
                               settings: AppSettings = AppSettings(), now: Date = Date()) -> Resolution {
        switch source {
        case .savedPlace(let id):
            guard let place = store.savedPlaces.first(where: { $0.id == id }),
                  let board = board(for: place, location: location, catalog: catalog)
            else { return .needsSetup }
            return .board(board)
        case .auto(let mode):
            return resolveAuto(mode: mode, rank: 0, location: location, store: store, catalog: catalog,
                               settings: settings)
        case .autoSecond:
            // Also skip what a plain Auto widget last showed (it may not have reloaded since we moved).
            let shown = store.autoShown.flatMap {
                now.timeIntervalSince($0.at) <= autoShownFreshFor ? $0.stationID : nil
            }
            return resolveAuto(mode: nil, rank: 1, location: location, store: store, catalog: catalog,
                               settings: settings, skipStationID: shown)
        }
    }

    /// Past this, a recorded Auto station is ignored (e.g. that Auto widget was removed).
    static let autoShownFreshFor: TimeInterval = 3600
    /// How many nearest stations 2nd closest checks for one with different trains before falling back.
    static let differentTrainsSearchLimit = 30

    /// Auto's candidates in order (the first saved place containing the location, then nearest
    /// stations, each station once); `rank` 0 is plain Auto, 1 is Auto (2nd closest).
    /// The pick is the first candidate at or after `rank` that isn't `skipStationID`.

    private static func resolveAuto(mode: Mode?, rank: Int, location: CodableLocation?,
                                    store: SharedStore, catalog: StationCatalog,
                                    settings: AppSettings, skipStationID: String? = nil) -> Resolution {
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
            var candidates: [ResolvedBoard] = []
            func isNew(_ station: Station) -> Bool { !candidates.contains { $0.station.id == station.id } }
            // First containing place in list order; the global radius replaces the per-place one.
            // Only plain Auto shows a place: 2nd closest just skips that place's station.
            for place in places
            where StationCatalog.haversine(loc.latitude, loc.longitude, place.latitude, place.longitude)
                <= settings.favoritesRadiusMeters {
                if let board = placeBoard(place, loc) {
                    if rank == 0 {
                        store.lastUsedPlaceID = place.id
                        return .board(board)
                    }
                    candidates.append(board)
                    break
                }
            }
            // Vacation = far from every system Auto includes, not just the requested one.
            // Not when a place is in range: then Auto shows that place, so it isn't vacation.
            if settings.vacationMode, candidates.isEmpty,
               let any = catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                         modes: settings.effectiveAutoModes.union(allowed), limit: 1).first,
               any.meters > AppSettings.vacationThresholdMeters {
                // Auto falls back to the first saved place; 2nd closest to the next place on another station.
                let autoFallback = places.first.flatMap { board(for: $0, location: loc, catalog: catalog) }
                guard rank > 0 else { return .vacation(fallback: autoFallback) }
                let next = places.dropFirst().lazy
                    .compactMap { board(for: $0, location: loc, catalog: catalog) }
                    .first { $0.station.id != autoFallback?.station.id }
                return .vacation(fallback: next)
            }
            // 2nd closest prefers the nearest station with a train that neither Auto's pick nor the
            // station Auto last showed has (all their daytime routes, even ones a place hides).
            if rank == 1, let autoPick = candidates.first?.station
                ?? catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                   modes: allowed, limit: 1).first?.station {
                let autoRoutes = Set(autoPick.routes)
                    .union(skipStationID.flatMap { catalog.station(id: $0)?.routes } ?? [])
                for nearest in catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                               modes: allowed, limit: differentTrainsSearchLimit)
                where nearest.station.id != autoPick.id && nearest.station.id != skipStationID
                    && !Set(nearest.station.routes).isSubset(of: autoRoutes) {
                    return .board(ResolvedBoard(station: nearest.station, direction: nil, allowedRoutes: nil,
                                                place: nil, meters: nearest.meters))
                }
            }
            // The skipped station still takes its place in the order, so skipping Auto's own pick
            // (an up-to-date Auto) doesn't push 2nd closest out to the 3rd nearest.
            for nearest in catalog.nearest(latitude: loc.latitude, longitude: loc.longitude,
                                           modes: allowed,
                                           limit: rank + 1 + candidates.count + (skipStationID == nil ? 0 : 1))
            where isNew(nearest.station) {
                candidates.append(ResolvedBoard(station: nearest.station, direction: nil, allowedRoutes: nil,
                                                place: nil, meters: nearest.meters))
                if let pick = candidates.dropFirst(rank).first(where: { $0.station.id != skipStationID }) {
                    return .board(pick)
                }
            }
        }
        // Only plain Auto falls back to the place it last used.
        if rank == 0, let id = store.lastUsedPlaceID,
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
        let place = place.normalized(for: station)   // same rule as the editor
        // PATH arrivals carry the feed's own ToNY/ToNJ label, so its routes aren't narrowed by direction:
        // a train the feed lists this way still shows even if the 33S/WTC rule doesn't expect it.
        var shown: [Direction: Set<String>] = [:]
        for d in place.directions {
            shown[d] = Set(station.mode == .path ? station.routes : station.routes(toward: d))
                .subtracting(place.hidden(d))
        }
        return ResolvedBoard(station: station, direction: shown.count == 1 ? shown.keys.first : nil,
                             allowedRoutes: shown.values.reduce(into: Set<String>()) { $0.formUnion($1) },
                             place: place, meters: meters, routesByDirection: shown)
    }
}
