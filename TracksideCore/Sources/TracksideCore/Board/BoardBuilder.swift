import Foundation

public enum WidgetSize: Sendable { case small, medium, large, circular, rectangular }

public struct BoardRow: Hashable, Sendable {
    public let route: String
    public let direction: Direction
    public let label: String
    public let times: [Date]
    public let hasAlert: Bool
    public let colorHex: String?
    public let tracks: [String?]     // rail: parallel to `times`; subway/PATH: []

    public init(route: String, direction: Direction, label: String, times: [Date],
                hasAlert: Bool, colorHex: String?, tracks: [String?] = []) {
        self.route = route
        self.direction = direction
        self.label = label
        self.times = times
        self.hasAlert = hasAlert
        self.colorHex = colorHex
        self.tracks = tracks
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

    /// Subway/PATH: one row per (route, direction), up to 3 times each.
    /// Railroads: one row per departure, labelled by its last stop, with its track.
    /// Soonest first, capped by widget size.
    /// Never returns an empty array: if nothing is upcoming, a single "No trains" row.
    public static func rows(snapshot: StationSnapshot, station: Station, direction: Direction?,
                            allowedRoutes: Set<String>?, size: WidgetSize, now: Date,
                            label: TrainLabel = .direction, catalog: StationCatalog = .bundled) -> [BoardRow] {
        let rows = allRows(snapshot: snapshot, station: station, direction: direction,
                           allowedRoutes: allowedRoutes, now: now, label: label, catalog: catalog)
        guard !rows.isEmpty else {
            return [BoardRow(route: "", direction: direction ?? .north, label: "No trains",
                             times: [], hasAlert: false, colorHex: nil)]
        }
        return Array(rows.prefix(cap(for: size)))
    }

    /// The row a Live Activity follows. Subway/PATH: the grouped row for (route, direction) with that
    /// label (the first one if no label matches). Railroads: up to 3 departures with the same route,
    /// direction and last stop, with tracks. Nil when none is upcoming.
    public static func tracked(route: String, direction: Direction, label: String, snapshot: StationSnapshot,
                               station: Station, now: Date, trainLabel: TrainLabel,
                               catalog: StationCatalog = .bundled) -> BoardRow? {
        if station.mode.isRail {
            let list = upcoming(snapshot: snapshot, direction: direction, allowedRoutes: [route], now: now)
                .filter { railLabel(for: $0, station: station, catalog: catalog) == label }
                .prefix(timesPerRow)
            guard let first = list.first else { return nil }
            return BoardRow(route: route, direction: direction, label: label, times: list.map(\.time),
                            hasAlert: snapshot.alerts.contains { $0.routes.contains(route) },
                            colorHex: first.colorHex, tracks: list.map(\.track))
        }
        let candidates = allRows(snapshot: snapshot, station: station, direction: direction,
                                 allowedRoutes: [route], now: now, label: trainLabel, catalog: catalog)
        return candidates.first { $0.label == label } ?? candidates.first
    }

    private static func upcoming(snapshot: StationSnapshot, direction: Direction?,
                                 allowedRoutes: Set<String>?, now: Date) -> [Arrival] {
        snapshot.arrivals
            .filter { $0.time >= now }
            .filter { direction == nil || $0.direction == direction }
            .filter { allowedRoutes == nil || allowedRoutes!.contains($0.route) }
            .sorted { $0.time < $1.time }
    }

    /// Uncapped rows, soonest first; empty when nothing is upcoming.
    private static func allRows(snapshot: StationSnapshot, station: Station, direction: Direction?,
                                allowedRoutes: Set<String>?, now: Date, label: TrainLabel,
                                catalog: StationCatalog) -> [BoardRow] {
        struct Key: Hashable { let route: String; let direction: Direction; let label: String }

        let upcoming = upcoming(snapshot: snapshot, direction: direction, allowedRoutes: allowedRoutes, now: now)

        if station.mode.isRail {
            return upcoming.map { a in
                BoardRow(route: a.route, direction: a.direction,
                         label: railLabel(for: a, station: station, catalog: catalog),
                         times: [a.time], hasAlert: snapshot.alerts.contains { $0.routes.contains(a.route) },
                         colorHex: a.colorHex, tracks: [a.track])
            }
        }

        var order: [Key] = []
        var groups: [Key: [Arrival]] = [:]
        for a in upcoming {
            // Only last-stop labels split rows; direction labels keep the old (route, direction) grouping.
            let k = Key(route: a.route, direction: a.direction,
                        label: label == .lastStop && station.mode == .subway
                            ? rowLabel(for: a, station: station, style: label, catalog: catalog) : "")
            if groups[k] == nil { order.append(k) }
            groups[k, default: []].append(a)
        }

        // `order` follows first appearance in the time-sorted list, so rows are already soonest-first.
        return order.map { k -> BoardRow in
            let list = groups[k]!
            let first = list[0]
            return BoardRow(
                route: k.route,
                direction: k.direction,
                label: rowLabel(for: first, station: station, style: label, catalog: catalog),
                times: list.prefix(timesPerRow).map(\.time),
                hasAlert: snapshot.alerts.contains { $0.routes.contains(k.route) },
                colorHex: first.colorHex)
        }
    }

    /// Railroads always use the trip's last stop (within the station's mode), whatever the Train label setting.
    private static func railLabel(for a: Arrival, station: Station, catalog: StationCatalog) -> String {
        rowLabel(for: a, station: station, style: .lastStop, catalog: catalog)
    }

    private static func rowLabel(for a: Arrival, station: Station, style: TrainLabel,
                                 catalog: StationCatalog) -> String {
        if station.mode == .path { return a.headsign }
        if style == .lastStop, let last = a.lastStopID,
           let name = catalog.stations.first(where: { $0.mode == station.mode && $0.stopIDs.contains(last) })?.name {
            return name
        }
        let fallback = a.direction == .north ? station.northLabel : station.southLabel
        guard let labels = station.stopLabels[a.stopID], labels.count == 2 else { return fallback }
        let l = labels[a.direction == .north ? 0 : 1]
        return l.isEmpty ? fallback : l
    }
}
