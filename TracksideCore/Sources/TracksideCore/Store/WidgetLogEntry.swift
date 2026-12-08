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
    /// The location Auto resolved from; nil for older entries and when there was none.
    public let location: LocationNote?

    /// Where the widget thought it was, and how far that was from the nearest saved place.
    public struct LocationNote: Codable, Hashable, Sendable {
        public let age: TimeInterval          // seconds between the fix and the reload
        public let accuracy: Double?          // meters; nil when it came from the stored last-known fix
        public let fromWidget: Bool           // false = the stored last-known fix was used
        public let place: String?             // nearest saved place's name
        public let placeMeters: Double?

        public init(age: TimeInterval, accuracy: Double?, fromWidget: Bool, place: String?, placeMeters: Double?) {
            self.age = age
            self.accuracy = accuracy
            self.fromWidget = fromWidget
            self.place = place
            self.placeMeters = placeMeters
        }

        public init(fix: CodableLocation, accuracy: Double?, fromWidget: Bool, places: [SavedPlace], now: Date) {
            let nearest = places
                .map { ($0.name, StationCatalog.haversine(fix.latitude, fix.longitude, $0.latitude, $0.longitude)) }
                .min { $0.1 < $1.1 }
            self.init(age: now.timeIntervalSince(fix.at), accuracy: accuracy, fromWidget: fromWidget,
                      place: nearest?.0, placeMeters: nearest?.1)
        }
    }

    public init(at: Date, family: String, station: String?, path: Path,
                snapshotAge: TimeInterval?, fetchSeconds: Double?, location: LocationNote? = nil) {
        self.at = at
        self.family = family
        self.station = station
        self.path = path
        self.snapshotAge = snapshotAge
        self.fetchSeconds = fetchSeconds
        self.location = location
    }
}
