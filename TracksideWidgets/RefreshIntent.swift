import AppIntents
import WidgetKit
import TracksideCore

/// The ↻ button: refetch the shown station(s) now, then reload every timeline (which redoes the GPS lookup).
/// Nearest Two has one ↻ for both halves: `otherStationID` is its bottom station.
struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Trains"
    static let isDiscoverable = false

    @Parameter(title: "Station ID")
    var stationID: String?

    @Parameter(title: "Other Station ID")
    var otherStationID: String?

    init() {}
    init(stationID: String?, otherStationID: String? = nil) {
        self.stationID = stationID
        self.otherStationID = otherStationID
    }

    func perform() async throws -> some IntentResult {
        async let first: Void = Self.refresh(stationID)
        async let second: Void = Self.refresh(otherStationID == stationID ? nil : otherStationID)
        _ = await (first, second)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }

    private static func refresh(_ stationID: String?) async {
        guard let stationID, let station = StationCatalog.bundled.station(id: stationID) else { return }
        if let snapshot = await WidgetStore.client().refresh(station) {
            await LiveActivityController.update(with: snapshot)
        }
    }
}
