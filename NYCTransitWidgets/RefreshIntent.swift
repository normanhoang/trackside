import AppIntents
import WidgetKit
import TransitCore

/// The ↻ button: refetch the shown station now, then reload every timeline (which redoes the GPS lookup).
struct RefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Trains"
    static let isDiscoverable = false

    @Parameter(title: "Station ID")
    var stationID: String?

    init() {}
    init(stationID: String?) { self.stationID = stationID }

    func perform() async throws -> some IntentResult {
        if let stationID, let station = StationCatalog.bundled.station(id: stationID) {
            _ = await WidgetStore.client().refresh(station)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
