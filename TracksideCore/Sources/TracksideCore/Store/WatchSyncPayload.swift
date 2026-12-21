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

    /// Every key is optional and a missing one keeps its default. Unknown keys are ignored.
    /// An unreadable `settings` or `sentAt` keeps its default, but an unreadable `places` throws:
    /// one bad place must not decode to `[]` and wipe every place on the watch.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let places = try c.decodeIfPresent([SavedPlace].self, forKey: .places) ?? []
        self.init(places: places, settings: value(.settings, AppSettings()),
                  sentAt: value(.sentAt, .distantPast))
    }

    public func encoded() throws -> Data { try Self.encoder.encode(self) }

    /// Nil when `data` isn't a JSON object, or when `places` is present but unreadable.
    public static func decoded(from data: Data) -> WatchSyncPayload? {
        try? decoder.decode(WatchSyncPayload.self, from: data)
    }

    // Dates go over the wire as ISO 8601 with fractional seconds, so two sends within one second
    // still order correctly. Decoding also accepts whole-second strings.
    private static func isoFormatter(fractional: Bool) -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = fractional ? [.withInternetDateTime, .withFractionalSeconds] : [.withInternetDateTime]
        return f
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(isoFormatter(fractional: true).string(from: date))
        }
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            if let date = isoFormatter(fractional: true).date(from: s) ?? isoFormatter(fractional: false).date(from: s) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid ISO 8601 date: \(s)")
        }
        return d
    }()
}
