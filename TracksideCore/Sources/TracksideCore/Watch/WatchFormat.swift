import Foundation

/// Text for the watch: the Big view's huge next time, the gray line under it,
/// the round complication, and the "near last location" label.
public enum WatchFormat {
    /// Subway/PATH: ("1", "min"). Rail: ("8:51", "PM"), split from `USFormat.clock`.
    /// No times: ("--", "").
    public static func bigTime(_ row: BoardRow, isRail: Bool, now: Date) -> (value: String, unit: String) {
        guard let first = row.times.first else { return ("--", "") }
        if isRail {
            let parts = USFormat.clock(first).split(separator: " ", maxSplits: 1)
            return (String(parts[0]), parts.count > 1 ? String(parts[1]) : "")
        }
        return (String(USFormat.minutes(until: first, now: now)), "min")
    }

    /// Subway/PATH: "then 12 · 25 min" from the 2nd and 3rd times ("then 12 min" with
    /// only two). Rail: "Track 4" when the first track is known. Otherwise nil.
    public static func thenLine(_ row: BoardRow, isRail: Bool, now: Date) -> String? {
        if isRail {
            guard let track = row.tracks.first ?? nil, !track.isEmpty else { return nil }
            return "Track \(track)"
        }
        let later = row.times.dropFirst().prefix(2).map { String(USFormat.minutes(until: $0, now: now)) }
        guard !later.isEmpty else { return nil }
        return "then \(later.joined(separator: " · ")) min"
    }

    /// Subway/PATH: "4m". Rail: "8:51". "≈" when approximate; subway `clockOnly`
    /// shows "≈8:51" (R21). Expired or no times: "--".
    public static func circular(_ row: BoardRow, isRail: Bool, freshness: Freshness, now: Date) -> String {
        guard freshness != .expired, let first = row.times.first else { return "--" }
        let prefix = freshness.isApproximate ? "≈" : ""
        if isRail || freshness == .clockOnly {
            return prefix + USFormat.shortClock(first)
        }
        return prefix + "\(USFormat.minutes(until: first, now: now))m"
    }

    /// nil for a live fix, otherwise "near last location".
    public static func locationLabel(_ c: ChosenLocation) -> String? {
        c.isLive ? nil : "near last location"
    }
}
