import Foundation

/// One widget timeline call, for Settings → About → Widget activity.
public struct WidgetLogEntry: Codable, Hashable, Sendable {
    public enum Path: String, Codable, Sendable { case reused, fetched, fetchFailed, noStation }

    public let at: Date
    public let family: String
    public let station: String?
    public let path: Path
    public let snapshotAge: TimeInterval?   // seconds; nil when there is no snapshot
    public let fetchSeconds: Double?

    public init(at: Date, family: String, station: String?, path: Path,
                snapshotAge: TimeInterval?, fetchSeconds: Double?) {
        self.at = at
        self.family = family
        self.station = station
        self.path = path
        self.snapshotAge = snapshotAge
        self.fetchSeconds = fetchSeconds
    }
}
