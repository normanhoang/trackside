import AppIntents
import WidgetKit
import TracksideCore

struct TransitConfigIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Trains"
    static let description = IntentDescription("Live train times for a saved place or the nearest station.")

    /// Nil (never picked) means Auto.
    @Parameter(title: "Show")
    var source: SourceEntity?

    init() {}
    init(source: SourceEntity) { self.source = source }
}

/// A widget source as an App Intents entity. The ID encodes the `WidgetSource`:
/// `auto`, `auto-2nd`, `auto-subway`, `auto-path`, `auto-lirr`, `auto-mnr`, `place.<uuid>`.
/// IDs from removed pinned-station widgets (`station.…`) resolve to nil, so those widgets show Auto.
struct SourceEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Source"
    static var defaultQuery = SourceQuery()

    let id: String
    let title: String
    let subtitle: String?

    var displayRepresentation: DisplayRepresentation {
        if let subtitle { DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)") }
        else { DisplayRepresentation(title: "\(title)") }
    }

    static let auto = SourceEntity(id: "auto", title: "Auto", subtitle: "Saved place if near one, else nearest station")
    static let autos: [SourceEntity] = [
        auto,
        SourceEntity(id: "auto-2nd", title: "Auto (2nd closest)", subtitle: "Next saved place or station after Auto"),
        SourceEntity(id: "auto-subway", title: "Auto Subway", subtitle: "Nearest subway station"),
        SourceEntity(id: "auto-path", title: "Auto PATH", subtitle: "Nearest PATH station"),
        SourceEntity(id: "auto-lirr", title: "Auto LIRR", subtitle: "Nearest LIRR station"),
        SourceEntity(id: "auto-mnr", title: "Auto Metro-North", subtitle: "Nearest Metro-North station"),
    ]

    static func place(_ p: SavedPlace, catalog: StationCatalog) -> SourceEntity {
        SourceEntity(id: "place.\(p.id.uuidString)", title: p.name,
                     subtitle: catalog.station(id: p.stationID)?.name)
    }

    /// Rebuilds an entity from its ID; nil when the place no longer exists.
    static func from(id: String, places: [SavedPlace], catalog: StationCatalog) -> SourceEntity? {
        if let a = autos.first(where: { $0.id == id }) { return a }
        let parts = id.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        switch parts.first {
        case "place":
            guard parts.count == 2, let p = places.first(where: { $0.id.uuidString == parts[1] }) else { return nil }
            return place(p, catalog: catalog)
        default:
            return nil
        }
    }

    var widgetSource: WidgetSource {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        switch parts.first {
        case "auto-2nd": return .autoSecond
        case "auto-subway": return .auto(mode: .subway)
        case "auto-path": return .auto(mode: .path)
        case "auto-lirr": return .auto(mode: .lirr)
        case "auto-mnr": return .auto(mode: .mnr)
        case "place":
            if parts.count == 2, let uuid = UUID(uuidString: parts[1]) { return .savedPlace(uuid) }
        default: break
        }
        return .auto(mode: nil)
    }
}

struct SourceQuery: EntityStringQuery {
    private var catalog: StationCatalog { .bundled }
    private var places: [SavedPlace] { WidgetStore.shared.savedPlaces }

    func entities(for identifiers: [SourceEntity.ID]) async throws -> [SourceEntity] {
        let places = places
        return identifiers.compactMap { SourceEntity.from(id: $0, places: places, catalog: catalog) }
    }

    func suggestedEntities() async throws -> [SourceEntity] {
        SourceEntity.autos + places.map { SourceEntity.place($0, catalog: catalog) }
    }

    func entities(matching string: String) async throws -> [SourceEntity] {
        let q = string.lowercased()
        return try await suggestedEntities().filter { $0.title.lowercased().contains(q) }
    }

    func defaultResult() async -> SourceEntity? { .auto }
}
