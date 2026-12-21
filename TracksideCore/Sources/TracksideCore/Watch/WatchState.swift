import Foundation

public enum WatchView: String, Codable, Sendable { case list, big }

/// What the watch remembers between launches: the last view, and per station the last direction shown in Big.
public struct WatchState: Codable, Hashable, Sendable {
    public var lastView: WatchView = .list
    public var directionByStation: [String: Direction] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey { case lastView, directionByStation }

    /// Every key is optional; a missing or unreadable value (e.g. an unknown `lastView`) keeps that field's default.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        lastView = value(.lastView, lastView)
        directionByStation = value(.directionByStation, directionByStation)
    }
}
