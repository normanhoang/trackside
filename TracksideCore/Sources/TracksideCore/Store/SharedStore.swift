import Foundation

public struct StationSnapshot: Codable, Sendable {
    public let stationID: String
    public let arrivals: [Arrival]
    public let alerts: [ServiceAlert]
    public let fetchedAt: Date

    public init(stationID: String, arrivals: [Arrival], alerts: [ServiceAlert], fetchedAt: Date) {
        self.stationID = stationID
        self.arrivals = arrivals
        self.alerts = alerts
        self.fetchedAt = fetchedAt
    }
}

/// The station a plain Auto widget last showed, so Auto (2nd closest) can avoid it
/// while the two widgets reload at different times.
public struct AutoShown: Codable, Sendable, Equatable {
    public let stationID: String
    public let at: Date

    public init(stationID: String, at: Date) {
        self.stationID = stationID
        self.at = at
    }
}

/// JSON-file store shared by the app and widgets: one file per station snapshot,
/// plus `places.json`, `state.json`, `auto-shown.json`, `widget-log.json`, `watch-sync.json` and `watch-state.json`. Writes are atomic.
public final class SharedStore: @unchecked Sendable {
    public static let appGroupID = "group.com.normanhoang.trackside"

    private struct State: Codable {
        var lastUsedPlaceID: UUID?
        var lastKnownLocation: CodableLocation?
    }

    private struct WatchSyncState: Codable {
        var sentAt: Date
    }

    private static let widgetLogLimit = 50

    private let directory: URL
    private let lock = NSLock()

    public init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The App Group container (iOS/macOS). Nil where the group is unavailable.
    public static func appGroup() -> SharedStore? {
        #if os(Linux)
        return nil   // no App Groups on Linux
        #else
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            return nil
        }
        return SharedStore(directory: url)
        #endif
    }

    public func snapshot(stationID: String) -> StationSnapshot? {
        lock.withLock { read(StationSnapshot.self, from: snapshotFile(stationID)) }
    }

    public func save(_ s: StationSnapshot) {
        lock.withLock { write(s, to: snapshotFile(s.stationID)) }
    }

    public var savedPlaces: [SavedPlace] {
        get { lock.withLock { read([SavedPlace].self, from: file("places.json")) ?? [] } }
        set { lock.withLock { write(newValue, to: file("places.json")) } }
    }

    public var settings: AppSettings {
        get { lock.withLock { read(AppSettings.self, from: file("settings.json")) ?? AppSettings() } }
        set { lock.withLock { write(newValue, to: file("settings.json")) } }
    }

    /// Watch side only.
    public var watchState: WatchState {
        get { lock.withLock { read(WatchState.self, from: file("watch-state.json")) ?? WatchState() } }
        set { lock.withLock { write(newValue, to: file("watch-state.json")) } }
    }

    public var lastUsedPlaceID: UUID? {
        get { lock.withLock { readState().lastUsedPlaceID } }
        set { lock.withLock { var s = readState(); s.lastUsedPlaceID = newValue; write(s, to: file("state.json")) } }
    }

    public var lastKnownLocation: CodableLocation? {
        get { lock.withLock { readState().lastKnownLocation } }
        set { lock.withLock { var s = readState(); s.lastKnownLocation = newValue; write(s, to: file("state.json")) } }
    }

    /// Writes `location` only when it's newer (`at`) than the stored fix. Compare and write share one lock.
    public func updateLastKnownLocationIfNewer(_ location: CodableLocation) {
        lock.withLock {
            var s = readState()
            if let stored = s.lastKnownLocation, stored.at >= location.at { return }
            s.lastKnownLocation = location
            write(s, to: file("state.json"))
        }
    }

    /// Watch side: writes the phone's places and settings only when `p` was sent after the last applied payload
    /// (its `sentAt` is kept in `watch-sync.json`). Returns whether it was applied. Compare and writes share one lock.
    public func applySync(_ p: WatchSyncPayload) -> Bool {
        lock.withLock {
            if let stored = read(WatchSyncState.self, from: file("watch-sync.json")), stored.sentAt >= p.sentAt {
                return false
            }
            write(p.places, to: file("places.json"))
            write(p.settings, to: file("settings.json"))
            write(WatchSyncState(sentAt: p.sentAt), to: file("watch-sync.json"))
            return true
        }
    }

    /// Written only by widgets (plain Auto), in its own file so it can't clobber app writes.
    public var autoShown: AutoShown? {
        get { lock.withLock { read(AutoShown.self, from: file("auto-shown.json")) } }
        set { lock.withLock { write(newValue, to: file("auto-shown.json")) } }
    }

    /// Oldest first. A corrupt file reads as empty.
    public var widgetLog: [WidgetLogEntry] {
        lock.withLock { readWidgetLog() }
    }

    public func appendWidgetLog(_ entry: WidgetLogEntry) {
        lock.withLock {
            let log = (readWidgetLog() + [entry]).suffix(Self.widgetLogLimit)
            write(Array(log), to: file("widget-log.json"))
        }
    }

    // MARK: - Private (call with lock held)

    private func file(_ name: String) -> URL { directory.appendingPathComponent(name) }

    private func snapshotFile(_ stationID: String) -> URL {
        // Station IDs are catalog-controlled, but never let one escape the directory.
        let safe = stationID.map { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" ? String($0) : "_" }.joined()
        return file("snapshot-\(safe).json")
    }

    private func readState() -> State { read(State.self, from: file("state.json")) ?? State() }

    private func readWidgetLog() -> [WidgetLogEntry] {
        read([WidgetLogEntry].self, from: file("widget-log.json")) ?? []
    }

    private func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder.decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? Self.encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()
}
