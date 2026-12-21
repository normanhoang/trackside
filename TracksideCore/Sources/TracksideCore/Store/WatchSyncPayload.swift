import Foundation

/// What the iPhone sends the watch: the saved places and settings, stamped with when they were sent.
public struct WatchSyncPayload: Codable, Hashable, Sendable {
    /// The key the payload's data is stored under in the WatchConnectivity application context.
    public static let contextKey = "payload"

    public var places: [SavedPlace]
    public var settings: AppSettings
    public var sentAt: Date

    public init(places: [SavedPlace], settings: AppSettings, sentAt: Date) {
        self.places = places
        self.settings = settings
        self.sentAt = sentAt
    }

    private enum CodingKeys: String, CodingKey { case places, settings, sentAt }

    /// Every key is optional; a missing or unreadable value keeps its default. Unknown keys are ignored.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        self.init(places: value(.places, []), settings: value(.settings, AppSettings()),
                  sentAt: value(.sentAt, .distantPast))
    }

    public func encoded() throws -> Data { try Self.encoder.encode(self) }

    /// Nil when `data` isn't a JSON object.
    public static func decoded(from data: Data) -> WatchSyncPayload? {
        try? decoder.decode(WatchSyncPayload.self, from: data)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
