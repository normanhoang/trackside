import Foundation

public enum Freshness: Sendable, Equatable {
    /// `clockOnly` is widgets only (R21): too old to count down, so times show as "≈8:51".
    case live, estimated, clockOnly, expired

    /// Dimmed, with a "≈".
    public var isApproximate: Bool { self == .estimated || self == .clockOnly }

    /// Past 10 min, an empty board only means the saved predictions ran out.
    public var canClaimNoTrains: Bool { self == .live || self == .estimated }
}

public enum FreshnessPolicy {
    public static let estimatedAfter: TimeInterval = 120
    public static let expiredAfter: TimeInterval = 600
    public static let widgetExpiredAfter: TimeInterval = 1800

    /// The app's rule: never `clockOnly`.
    public static func state(fetchedAt: Date, now: Date) -> Freshness {
        let age = now.timeIntervalSince(fetchedAt)
        if age >= expiredAfter { return .expired }
        if age >= estimatedAfter { return .estimated }
        return .live   // includes negative age (clock skew)
    }

    /// The widgets' rule (R21): like the app's, but `clockOnly` from 10 to 30 min.
    public static func widgetState(fetchedAt: Date, now: Date) -> Freshness {
        let appState = state(fetchedAt: fetchedAt, now: now)
        let withinWindow = now.timeIntervalSince(fetchedAt) < widgetExpiredAfter
        return appState == .expired && withinWindow ? .clockOnly : appState
    }

    /// fetchedAt, then every 60 s up to +1800 s (31 dates), so passed trains drop off until widgets expire.
    public static func timelineDates(fetchedAt: Date) -> [Date] {
        (0...Int(widgetExpiredAfter / 60)).map { fetchedAt.addingTimeInterval(TimeInterval($0) * 60) }
    }
}
