import Foundation

public enum WidgetSize: Sendable { case small, medium, large, circular, rectangular }

public struct BoardRow: Hashable, Sendable {
    public let route: String
    public let direction: Direction
    public let label: String
    public let times: [Date]
    public let hasAlert: Bool
    public let colorHex: String?

    public init(route: String, direction: Direction, label: String, times: [Date],
                hasAlert: Bool, colorHex: String?) {
        self.route = route
        self.direction = direction
        self.label = label
        self.times = times
        self.hasAlert = hasAlert
        self.colorHex = colorHex
    }
}

public enum BoardBuilder {
    static let timesPerRow = 3

    static func cap(for size: WidgetSize) -> Int {
        switch size {
        case .small: 3
        case .medium, .large: 4
        case .rectangular: 2
        case .circular: 1
        }
    }

    /// One row per (route, direction), soonest first, capped by widget size.
    /// Never returns an empty array: if nothing is upcoming, a single "No trains" row.
    public static func rows(snapshot: StationSnapshot, station: Station, direction: Direction?,
                            allowedRoutes: Set<String>?, size: WidgetSize, now: Date) -> [BoardRow] {
        struct Key: Hashable { let route: String; let direction: Direction }

        let upcoming = snapshot.arrivals
            .filter { $0.time >= now }
            .filter { direction == nil || $0.direction == direction }
            .filter { allowedRoutes == nil || allowedRoutes!.contains($0.route) }
            .sorted { $0.time < $1.time }

        var order: [Key] = []
        var groups: [Key: [Arrival]] = [:]
        for a in upcoming {
            let k = Key(route: a.route, direction: a.direction)
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(a)
        }

        // `order` follows first appearance in the time-sorted list, so rows are already soonest-first.
        let rows = order.map { k -> BoardRow in
            let list = groups[k]!
            let first = list[0]
            return BoardRow(
                route: k.route,
                direction: k.direction,
                label: label(for: first, station: station),
                times: list.prefix(timesPerRow).map(\.time),
                hasAlert: snapshot.alerts.contains { $0.routes.contains(k.route) },
                colorHex: first.colorHex)
        }

        guard !rows.isEmpty else {
            return [BoardRow(route: "", direction: direction ?? .north, label: "No trains",
                             times: [], hasAlert: false, colorHex: nil)]
        }
        return Array(rows.prefix(cap(for: size)))
    }

    private static func label(for a: Arrival, station: Station) -> String {
        if station.mode == .path { return a.headsign }
        let fallback = a.direction == .north ? station.northLabel : station.southLabel
        guard let labels = station.stopLabels[a.stopID], labels.count == 2 else { return fallback }
        let l = labels[a.direction == .north ? 0 : 1]
        return l.isEmpty ? fallback : l
    }
}
