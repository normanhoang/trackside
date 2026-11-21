import Foundation

public enum AlertsParser {
    /// Unplanned types. The last three are LIRR / Metro-North wording (ruling R14).
    public static let allowedTypes: Set<String> = ["Delays", "Expect Delays", "Part Suspended", "Suspended",
                                                   "Some Delays", "Cancellations", "Delays & Cancellations"]

    private struct Feed: Decodable { let entity: [Lossy] }
    /// One malformed entity is skipped instead of failing the whole file.
    private struct Lossy: Decodable {
        let entity: Entity?
        init(from decoder: Decoder) throws { entity = try? Entity(from: decoder) }
    }
    private struct Entity: Decodable {
        let id: String
        let alert: Alert
    }
    private struct Alert: Decodable {
        let activePeriod: [Period]
        let informedEntity: [Informed]
        let headerText: Text?
        let mercury: Mercury?

        enum CodingKeys: String, CodingKey {
            case activePeriod = "active_period"
            case informedEntity = "informed_entity"
            case headerText = "header_text"
            case mercury = "transit_realtime.mercury_alert"
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            activePeriod = try c.decodeIfPresent([Period].self, forKey: .activePeriod) ?? []
            informedEntity = try c.decodeIfPresent([Informed].self, forKey: .informedEntity) ?? []
            headerText = try c.decodeIfPresent(Text.self, forKey: .headerText)
            mercury = try c.decodeIfPresent(Mercury.self, forKey: .mercury)
        }
    }
    private struct Period: Decodable { let start: Double?; let end: Double? }
    private struct Informed: Decodable {
        let routeID: String?
        enum CodingKeys: String, CodingKey { case routeID = "route_id" }
    }
    private struct Text: Decodable { let translation: [Translation] }
    private struct Translation: Decodable { let text: String; let language: String? }
    private struct Mercury: Decodable {
        let alertType: String?
        enum CodingKeys: String, CodingKey { case alertType = "alert_type" }
    }

    /// Unplanned alerts (allow-list types) with an active period containing `now`.
    /// A non-empty `routeMap` translates informed route_ids (railroad GTFS IDs → branch codes)
    /// and drops the ones it doesn't list.
    public static func activeUnplanned(from data: Data, now: Date,
                                       routeMap: [String: String] = [:]) throws -> [ServiceAlert] {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        let t = now.timeIntervalSince1970
        return feed.entity.compactMap(\.entity).compactMap { entity in
            let alert = entity.alert
            guard let type = alert.mercury?.alertType, allowedTypes.contains(type) else { return nil }
            let active = alert.activePeriod.contains { p in
                (p.start ?? 0) <= t && (p.end.map { t < $0 } ?? true)
            }
            guard active else { return nil }
            let translations = alert.headerText?.translation ?? []
            let header = (translations.first { $0.language == "en" } ?? translations.first)?.text ?? ""
            let raw = alert.informedEntity.compactMap(\.routeID)
            let routes = Set(routeMap.isEmpty ? raw : raw.compactMap { routeMap[$0] })
            return ServiceAlert(id: entity.id, type: type, header: header, routes: routes)
        }
    }
}
