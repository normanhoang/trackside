import AppIntents
import Foundation
import TransitCore

/// "Track this": starts a Live Activity for one route + direction at a station, from the
/// station's stored snapshot. A LiveActivityIntent in the app target, so it runs in the app.
struct TrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Track Train"
    static let isDiscoverable = false

    @Parameter(title: "Station ID") var stationID: String
    @Parameter(title: "Route") var route: String
    @Parameter(title: "Direction") var direction: String
    @Parameter(title: "Label") var label: String

    init() {}

    init(row: BoardRow, stationID: String) {
        self.stationID = stationID
        self.route = row.route
        self.direction = row.direction.rawValue
        self.label = row.label
    }

    func perform() async throws -> some IntentResult {
        guard let station = StationCatalog.bundled.station(id: stationID),
              let direction = Direction(rawValue: direction),
              let store = SharedStore.appGroup(),
              let snapshot = store.snapshot(stationID: stationID) else { return .result() }
        let rows = BoardBuilder.rows(snapshot: snapshot, station: station, direction: direction,
                                     allowedRoutes: [route], size: .large, now: Date(),
                                     label: store.settings.trainLabel)
        guard let row = rows.first(where: { $0.label == label }) ?? rows.first else { return .result() }
        try LiveActivityController.start(row: row, station: station, snapshot: snapshot)
        return .result()
    }
}
