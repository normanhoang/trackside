import Foundation
import TracksideCore

/// The watch widgets' location rules (W14), kept free of WidgetKit providers so they can be checked alone.
enum WatchWidgetLocation {
    /// No-location entries ask WidgetKit for a reload this much later.
    static let noLocationReload: TimeInterval = 900

    /// The app's rules: nothing when access is denied or restricted (W9); otherwise the stored or cached
    /// fix only while it's under 5 min old (`WatchLocation.choose`, never a live fix in a widget).
    static func pick(denied: Bool, stored: CodableLocation?, cached: CodableLocation?, now: Date) -> CodableLocation? {
        guard !denied else { return nil }
        return WatchLocation.choose(live: nil, stored: stored, cached: cached, now: now)?.location
    }

    /// Shown without calling the loader: rectangular "Open Trackside to find nearby stations",
    /// circular "--" (no board), reloading in 15 min.
    /// Widget Activity's location for a no-location reload: the newest fix it had and didn't use
    /// (cached only when strictly newer, as `WatchLocation.choose`). nil when denied or there's none.
    static func noLocationNote(denied: Bool, stored: CodableLocation?, cached: CodableLocation?,
                               places: [SavedPlace], now: Date) -> WidgetLogEntry.LocationNote? {
        guard !denied else { return nil }
        let useCached = usesCached(stored: stored, cached: cached)
        guard let fix = useCached ? cached : stored else { return nil }
        return WidgetLogEntry.LocationNote(fix: fix, accuracy: nil, fromWidget: useCached, places: places, now: now)
    }

    /// Whether the newest fix is Core Location's cached one (strictly newer, as `WatchLocation.choose`).
    static func usesCached(stored: CodableLocation?, cached: CodableLocation?) -> Bool {
        guard let cached else { return false }
        return stored.map { cached.at > $0.at } ?? true
    }

    /// The loader marks every fix it's given as the widget's own; the watch passes it the stored fix too,
    /// so its log line is relabeled "saved fix" when that's what was used.
    static func relabel(_ note: WidgetLogEntry.LocationNote?, fromWidget: Bool) -> WidgetLogEntry.LocationNote? {
        note.map { .init(age: $0.age, accuracy: $0.accuracy, fromWidget: fromWidget,
                         place: $0.place, placeMeters: $0.placeMeters) }
    }

    static func noLocation(settings: AppSettings, now: Date) -> (entries: [TransitEntry], reload: Date) {
        let entry = TransitEntry(date: now, resolution: .needsSetup, snapshot: nil, freshness: .expired,
                                 settings: settings, source: .auto(mode: nil))
        return ([entry], now.addingTimeInterval(noLocationReload))
    }
}
