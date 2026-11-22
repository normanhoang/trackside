import Foundation

public enum Freshness: Sendable, Equatable { case live, estimated, expired }

public enum FreshnessPolicy {
    public static let estimatedAfter: TimeInterval = 120
    public static let expiredAfter: TimeInterval = 600

    public static func state(fetchedAt: Date, now: Date) -> Freshness {
        let age = now.timeIntervalSince(fetchedAt)
        if age >= expiredAfter { return .expired }
        if age >= estimatedAfter { return .estimated }
        return .live   // includes negative age (clock skew)
    }

    /// fetchedAt, then every 60 s up to +600 s (11 dates).
    public static func timelineDates(fetchedAt: Date) -> [Date] {
        (0...10).map { fetchedAt.addingTimeInterval(TimeInterval($0) * 60) }
    }
}
