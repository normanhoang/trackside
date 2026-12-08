import CoreLocation
import WidgetKit
import TracksideCore

/// One SharedStore per widget process: its lock is per instance.
enum WidgetStore {
    static let shared: SharedStore = SharedStore.appGroup() ?? SharedStore(
        directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))

    static func client() -> TransitClient {
        #if DEBUG
        // Verify hook: an App Group file named `debug-offline` makes every fetch fail,
        // so the 2/10/30-minute freshness states can be checked without a reload hiding them.
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroupID),
           FileManager.default.fileExists(atPath: dir.appendingPathComponent("debug-offline").path) {
            return TransitClient(fetcher: OfflineFetcher(), store: shared)
        }
        #endif
        return TransitClient(fetcher: URLSessionFetcher(), store: shared)
    }
}

#if DEBUG
private struct OfflineFetcher: HTTPFetching {
    func data(from url: URL) async throws -> Data { throw URLError(.notConnectedToInternet) }
}
#endif

struct TransitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TransitEntry { .placeholder }

    // Previews go through `load` so that only real timeline reloads are logged and record autoShown.
    func snapshot(for configuration: TransitConfigIntent, in context: Context) async -> TransitEntry {
        await WidgetLoader.load(source: Self.source(configuration)).entries.first ?? .placeholder
    }

    func timeline(for configuration: TransitConfigIntent, in context: Context) async -> Timeline<TransitEntry> {
        let loaded = await WidgetLoader.load(source: Self.source(configuration), recordAutoShown: true,
                                             log: WidgetLoader.logger(family: context.family.logName))
        return Timeline(entries: loaded.entries, policy: .after(loaded.reload))
    }

    private static func source(_ configuration: TransitConfigIntent) -> WidgetSource {
        (configuration.source ?? .auto).widgetSource
    }
}

/// One source's board over time, shared by every widget kind.
enum WidgetLoader {
    typealias Log = (Station?, WidgetLogEntry.Path, StationSnapshot?, Double?, WidgetLogEntry.LocationNote?) -> Void

    /// A snapshot this young (e.g. just fetched by ↻) is reused instead of fetching again.
    private static let reuseWithin: TimeInterval = 30

    /// Appends one widget-log line per load, stamped with when the load started.
    static func logger(family: String) -> Log {
        let at = Date()
        return { station, path, snapshot, fetchSeconds, location in
            WidgetStore.shared.appendWidgetLog(WidgetLogEntry(
                at: at, family: family, station: station?.name, path: path,
                snapshotAge: snapshot.map { Date().timeIntervalSince($0.fetchedAt) },
                fetchSeconds: fetchSeconds, location: location))
        }
    }

    /// The entries to show and when to ask iOS for the next reload.
    static func load(
        source: WidgetSource,
        recordAutoShown: Bool = false,
        log: Log = { _, _, _, _, _ in }
    ) async -> (entries: [TransitEntry], reload: Date) {
        let store = WidgetStore.shared
        let settings = store.settings
        let now = Date()

        let fix = currentLocation()
        let location = fix.map {
            CodableLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude, at: $0.timestamp)
        }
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
            WidgetLogEntry.LocationNote(fix: $0, accuracy: fix?.horizontalAccuracy, fromWidget: location != nil,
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
            let outcome = await WidgetStore.client().refreshOutcome(station)
            snapshot = outcome.snapshot
            log(station, outcome.fetched ? .fetched : .fetchFailed, snapshot, Date().timeIntervalSince(started), note)
            if let snapshot { await LiveActivityController.update(with: snapshot) }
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

    /// The cached fix (When In Use + NSWidgetWantsLocation); nil when unauthorized or none yet.
    private static func currentLocation() -> CLLocation? {
        let manager = CLLocationManager()
        guard manager.isAuthorizedForWidgetUpdates else { return nil }
        return manager.location
    }
}

extension WidgetFamily {
    var logName: String {
        switch self {
        case .systemSmall: "small"
        case .systemMedium: "medium"
        case .systemLarge: "large"
        case .accessoryRectangular: "rectangular"
        case .accessoryCircular: "circular"
        default: String(describing: self)
        }
    }
}
