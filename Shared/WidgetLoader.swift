import Foundation
import TracksideCore

/// One source's board over time, shared by every widget kind (iPhone widgets and watch widgets).
/// Each extension passes its own store, client and location.
enum WidgetLoader {
    typealias Log = (Station?, WidgetLogEntry.Path, StationSnapshot?, Double?, WidgetLogEntry.LocationNote?) -> Void

    /// A snapshot this young (e.g. just fetched by ↻) is reused instead of fetching again.
    private static let reuseWithin: TimeInterval = 30

    /// The entries to show and when to ask iOS for the next reload.
    static func load(
        source: WidgetSource,
        recordAutoShown: Bool = false,
        log: Log = { _, _, _, _, _ in },
        store: SharedStore,
        client: TransitClient,
        location: CodableLocation?,
        accuracy: Double?
    ) async -> (entries: [TransitEntry], reload: Date) {
        let settings = store.settings
        let now = Date()

        // Direct store writes: this fix, only when newer than the stored one, and autoShown below.
        // (SourceResolver itself also sets lastUsedPlaceID when plain Auto picks a place.)
        if let location { store.updateLastKnownLocationIfNewer(location) }

        let resolution = SourceResolver.resolve(source, location: location, store: store,
                                                catalog: .bundled, settings: settings, now: now)
        // A plain Auto widget on the home screen records what it shows, so Auto (2nd closest)
        // can avoid it. Gallery and configure previews don't: they aren't what's on screen.
        if recordAutoShown, source == .auto(mode: nil), case .board(let b) = resolution {
            store.autoShown = AutoShown(stationID: b.station.id, at: now)
        }
        // Logged so Widget Activity shows why Auto did or didn't pick a saved place.
        let note = (location ?? store.lastKnownLocation).map {
            WidgetLogEntry.LocationNote(fix: $0, accuracy: accuracy, fromWidget: location != nil,
                                        places: store.savedPlaces, now: now)
        }
        func entry(_ date: Date, _ snapshot: StationSnapshot?) -> TransitEntry {
            TransitEntry(date: date, resolution: resolution, snapshot: snapshot,
                         freshness: snapshot.map { FreshnessPolicy.widgetState(fetchedAt: $0.fetchedAt, now: date) } ?? .expired,
                         settings: settings, source: source)
        }

        let station: Station?
        switch resolution {
        case .board(let b): station = b.station
        case .vacation(let fallback): station = fallback?.station
        case .needsSetup, .systemOff: station = nil
        }
        guard let station else {
            log(nil, .noStation, nil, nil, note)
            return ([entry(now, nil)], now.addingTimeInterval(900))
        }

        var snapshot = store.snapshot(stationID: station.id)
        if snapshot.map({ now.timeIntervalSince($0.fetchedAt) >= reuseWithin }) ?? true {
            let started = Date()
            let outcome = await client.refreshOutcome(station)
            snapshot = outcome.snapshot
            log(station, outcome.fetched ? .fetched : .fetchFailed, snapshot, Date().timeIntervalSince(started), note)
            #if os(iOS)
            if let snapshot { await LiveActivityController.update(with: snapshot) }
            #endif
        } else {
            log(station, .reused, snapshot, nil, note)
        }
        guard let snapshot else {
            return ([entry(now, nil)], now.addingTimeInterval(300))
        }

        // One entry per minute for 30 minutes after the fetch; a stale snapshot starts at now.
        // Still ask for a reload at 10 minutes: the older times are only a fallback.
        let dates = [now] + FreshnessPolicy.timelineDates(fetchedAt: snapshot.fetchedAt).filter { $0 > now }
        let reload = max(snapshot.fetchedAt.addingTimeInterval(FreshnessPolicy.expiredAfter),
                         now.addingTimeInterval(300))   // don't spin when the stored snapshot is already old
        return (dates.map { entry($0, snapshot) }, reload)
    }
}
