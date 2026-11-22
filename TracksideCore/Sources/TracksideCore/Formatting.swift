import Foundation

public enum USFormat {
    private static let metersPerMile = 1609.34
    private static let feetPerMeter = 3.28084

    /// Under 0.1 mi: feet rounded to the nearest 50 (minimum 50). Otherwise miles, one decimal.
    public static func distance(meters: Double) -> String {
        if meters >= 0.1 * metersPerMile {
            return String(format: "%.1f mi", meters / metersPerMile)
        }
        let feet = max(50, Int((meters * feetPerMeter / 50).rounded()) * 50)
        return "\(feet) ft"
    }

    /// "8:42 AM" in America/New_York.
    public static func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    /// "8:51" in America/New_York (no AM/PM), for the circular widget.
    public static func shortClock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "America/New_York")
        formatter.dateFormat = "h:mm"
        return formatter.string(from: date)
    }

    /// Railroad departure: "8:51 PM · Trk 4", or "8:51 PM" when the track is unknown.
    public static func railTime(_ time: Date, track: String?) -> String {
        guard let track, !track.isEmpty else { return clock(time) }
        return "\(clock(time)) · Trk \(track)"
    }

    /// A short duration: "1.2 s".
    public static func seconds(_ value: TimeInterval) -> String {
        String(format: "%.1f s", value)
    }

    /// Whole minutes until `until`, floored, never negative.
    public static func minutes(until: Date, now: Date) -> Int {
        max(0, Int((until.timeIntervalSince(now) / 60).rounded(.down)))
    }

    /// A train time per the user's format. Past or under-a-minute times read as 0.
    public static func trainTime(_ time: Date, now: Date, format: TimeFormat) -> String {
        let m = minutes(until: time, now: now)
        switch format {
        case .minutesWithM: return "\(m)m"
        case .numberOnly: return "\(m)"
        case .clock: return clock(time)
        }
    }

    /// "now" / "2m ago" / "2h ago", or the exact clock time.
    public static func updated(fetchedAt: Date, now: Date, format: UpdatedFormat) -> String {
        switch format {
        case .exact: return clock(fetchedAt)
        case .relative:
            let age = max(0, now.timeIntervalSince(fetchedAt))
            if age < 60 { return "now" }
            if age < 3600 { return "\(Int(age / 60))m ago" }
            return "\(Int(age / 3600))h ago"
        }
    }
}
