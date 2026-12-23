import Foundation
import Observation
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
        /// Auto with location not allowed.
        case denied
    }

    let source: WidgetSource
    let store: SharedStore
    private let client: TransitClient

    private(set) var content: Content = .locating
    private(set) var snapshot: StationSnapshot?
    /// "near last location" until a live fix arrives.
    private(set) var locationLabel: String?
    private(set) var settings: AppSettings
    private var generation = 0

    init(source: WidgetSource, store: SharedStore) {
        self.source = source
        self.store = store
        self.client = TransitClient(fetcher: URLSessionFetcher(), store: store)
        self.settings = store.settings
    }

    func reload(location: WatchLocationService) async {
        generation += 1
        let gen = generation
        let now = Date()
        settings = store.settings
        let chosen = WatchLocation.choose(live: location.live, stored: store.lastKnownLocation,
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
        if snapshot?.stationID != station.id { snapshot = store.snapshot(stationID: station.id) }
        let fresh = await client.refresh(station)
        // A newer reload started while this one fetched: its result wins.
        guard gen == generation, let fresh, fresh.stationID == station.id else { return }
        snapshot = fresh
    }
}
