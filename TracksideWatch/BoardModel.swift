import Foundation
import MapKit
import Observation
import WidgetKit
import TracksideCore

/// One watch board: picks the location, resolves the source as the phone does, and fetches the feed.
@MainActor
@Observable
final class BoardModel {
    enum Content {
        case board(ResolvedBoard, vacation: Bool)
        case message(String)
        /// Auto with no fix under 5 min old.
        case locating
        /// Location not allowed (Auto never shows a board then, W9).
        case denied
    }

    let source: WidgetSource
    let store: SharedStore
    private let client: TransitClient
    /// A reload this soon after the last fetch of the same station reuses it, so a fix landing
    /// right after the refresh loop's reload doesn't fetch twice in one cycle.
    static let reuseWithin: TimeInterval = 30
    /// W13: walk time only within 1 mi; beyond that, distance alone and no MapKit lookup.
    private static let walkMaxMeters = 1609.34

    private(set) var content: Content = .locating
    private(set) var snapshot: StationSnapshot?
    /// "near last location" until a live fix arrives.
    private(set) var locationLabel: String?
    private(set) var settings: AppSettings
    /// The shown station's remembered direction (watch state). Set in the same main-actor turn as
    /// `content` and `snapshot`, so Big never computes a start row with another station's direction (W7).
    var remembered: Direction?
    /// The last station Auto resolved to, so a change reloads the watch face (W16).
    @ObservationIgnored private var lastAutoStationID: String?
    /// Walking time to each station (seconds), from MapKit.
    private(set) var etas: [String: TimeInterval] = [:]
    private var etaCache: [String: (seconds: TimeInterval, at: Date)] = [:]
    private var generation = 0

    init(source: WidgetSource, store: SharedStore) {
        self.source = source
        self.store = store
        self.client = TransitClient(fetcher: URLSessionFetcher(), store: store)
        self.settings = store.settings
    }

    var station: Station? {
        if case .board(let b, _) = content { return b.station }
        return nil
    }

    func reload(location: WatchLocationService) async {
        generation += 1
        let gen = generation
        let now = Date()
        settings = store.settings
        // W9: with access denied, no fix is used, not even a fresh stored one.
        let chosen = location.isDenied ? nil
            : WatchLocation.choose(live: location.live, stored: store.lastKnownLocation,
                                   cached: location.cached, now: now)
        locationLabel = chosen.flatMap(WatchFormat.locationLabel)
        if case .auto = source, chosen == nil {
            content = location.isDenied ? .denied : .locating
            snapshot = nil
            return
        }

        let station: Station?
        switch SourceResolver.resolve(source, location: chosen?.location, store: store,
                                      catalog: .bundled, settings: settings, now: now) {
        case .board(let b):
            content = .board(b, vacation: false)
            station = b.station
        case .vacation(let fallback?):
            content = .board(fallback, vacation: true)
            station = fallback.station
        case .vacation(nil):
            content = .message("No transit nearby")
            station = nil
        case .systemOff(let mode):
            content = .message("Turn on \(mode.displayName) in Settings")
            station = nil
        case .needsSetup:
            switch source {
            case .auto, .autoSecond: content = .message("Open Trackside to find nearby stations")
            case .savedPlace: content = .message("Place deleted")
            }
            station = nil
        }
        guard let station else {
            snapshot = nil
            return
        }
        // W16: the app's Auto station moved, so the watch face (also Auto) may be showing another one.
        if case .auto = source, station.id != lastAutoStationID {
            lastAutoStationID = station.id
            WidgetCenter.shared.reloadAllTimelines()
        }
        if snapshot?.stationID != station.id {
            snapshot = store.snapshot(stationID: station.id)
            remembered = store.watchState.directionByStation[station.id]
        }
        if let chosen, Self.isWalkable(content) { Task { await walkingETA(to: station, from: chosen.location) } }
        if let snapshot, now.timeIntervalSince(snapshot.fetchedAt) < Self.reuseWithin { return }
        let fresh = await client.refresh(station)
        // A newer reload started while this one fetched: its result wins.
        guard gen == generation, let fresh, fresh.stationID == station.id else { return }
        snapshot = fresh
    }

    /// Re-reads the shown station's remembered direction (it may have been saved by another screen).
    func rereadRemembered() {
        guard let station else { return }
        remembered = store.watchState.directionByStation[station.id]
    }

    /// The walk time to show for `board`: nil beyond 1 mi or before MapKit answers.
    func walkSeconds(to board: ResolvedBoard) -> TimeInterval? {
        guard let meters = board.meters, meters <= Self.walkMaxMeters else { return nil }
        return etas[board.station.id]
    }

    private static func isWalkable(_ content: Content) -> Bool {
        guard case .board(let b, _) = content, let meters = b.meters else { return false }
        return meters <= walkMaxMeters
    }

    /// MapKit walking time, cached per station for 5 min (the phone's AppModel.walkingETA pattern).
    private func walkingETA(to station: Station, from location: CodableLocation) async {
        if let cached = etaCache[station.id], Date().timeIntervalSince(cached.at) < 300 { return }
        let request = MKDirections.Request()
        request.source = MKMapItem(location: CLLocation(latitude: location.latitude, longitude: location.longitude),
                                   address: nil)
        request.destination = MKMapItem(
            location: CLLocation(latitude: station.latitude, longitude: station.longitude), address: nil)
        request.transportType = .walking
        guard let eta = try? await MKDirections(request: request).calculateETA() else { return }
        etaCache[station.id] = (eta.expectedTravelTime, Date())
        etas[station.id] = eta.expectedTravelTime
    }
}
