import Foundation

/// The location the watch board is built around. `isLive == false` means it
/// is a recent stored/cached fix, shown as "near last location".
public struct ChosenLocation: Equatable, Sendable {
    public let location: CodableLocation
    public let isLive: Bool

    public init(location: CodableLocation, isLive: Bool) {
        self.location = location
        self.isLive = isLive
    }
}

public enum WatchLocation {
    /// A fallback fix must be younger than this (seconds) to be used.
    public static let maxAge: TimeInterval = 300

    /// Live fix wins at any age. Otherwise the newer of `stored`/`cached`
    /// (ties prefer `stored`) if its age is under `maxAge`; future timestamps
    /// count. Never invents a location.
    public static func choose(
        live: CodableLocation?,
        stored: CodableLocation?,
        cached: CodableLocation?,
        now: Date
    ) -> ChosenLocation? {
        if let live { return ChosenLocation(location: live, isLive: true) }

        let newest: CodableLocation?
        switch (stored, cached) {
        case let (s?, c?): newest = c.at > s.at ? c : s
        case let (s?, nil): newest = s
        case let (nil, c?): newest = c
        case (nil, nil): newest = nil
        }

        guard let newest, now.timeIntervalSince(newest.at) < maxAge else { return nil }
        return ChosenLocation(location: newest, isLive: false)
    }
}
