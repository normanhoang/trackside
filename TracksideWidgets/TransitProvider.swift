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

/// iPhone widgets: the shared loader with this process's store, client and cached fix.
extension WidgetLoader {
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
        let fix = currentLocation()
        return await load(source: source, recordAutoShown: recordAutoShown, log: log,
                          store: WidgetStore.shared, client: WidgetStore.client(),
                          location: fix.map {
                              CodableLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude,
                                              at: $0.timestamp)
                          },
                          accuracy: fix?.horizontalAccuracy)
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
