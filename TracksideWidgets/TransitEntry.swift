import WidgetKit
import TracksideCore

struct TransitEntry: TimelineEntry {
    let date: Date
    let resolution: Resolution
    let snapshot: StationSnapshot?
    let freshness: Freshness
    let settings: AppSettings
    let source: WidgetSource

    /// The board to draw: the resolved one, or the vacation fallback.
    var board: ResolvedBoard? {
        switch resolution {
        case .board(let b): b
        case .vacation(let fallback): fallback
        case .needsSetup, .systemOff: nil
        }
    }

    /// LIRR / Metro-North board: one train per row, clock time + track.
    var isRail: Bool { board?.station.mode.isRail ?? false }

    var isVacation: Bool {
        if case .vacation = resolution { return true }
        return false
    }

    /// Text shown when there is no board to draw.
    var message: String {
        switch resolution {
        case .systemOff(let mode): "Turn on \(mode.displayName) in Settings"
        case .vacation: "No transit nearby"
        case .board, .needsSetup:
            switch source {
            // No location yet: opening the app saves one for the widgets.
            case .auto, .autoSecond: "Open Trackside to find nearby stations"
            // The widget's saved place was deleted: only Edit Widget fixes it.
            case .savedPlace: "Place deleted. Edit widget to pick another"
            }
        }
    }

    /// Rows recomputed at this entry's own date, so passed trains drop off.
    /// Nil (shown as "--") when there is no data, or old data has run out of trains.
    func rows(size: WidgetSize) -> [BoardRow]? {
        guard let board, let snapshot else { return nil }
        let rows = BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                                     allowedRoutes: board.allowedRoutes, size: size, now: date,
                                     routesByDirection: board.routesByDirection)
        if !freshness.canClaimNoTrains, rows.allSatisfy({ $0.times.isEmpty }) { return nil }
        return rows
    }

    /// Over 10 minutes old: the widget says when the data is from.
    var isOld: Bool { freshness == .clockOnly || freshness == .expired }

    /// Where the widget's station comes from: "➤" Auto (even when Auto picked a saved place),
    /// "♥" a chosen saved place; none when icons are hidden.
    var placeIcon: String? {
        guard settings.showPlaceIcons else { return nil }
        switch source {
        case .auto, .autoSecond: return "➤"
        case .savedPlace: return "♥"
        }
    }

    var title: String {
        guard let board else { return "Trackside" }
        return board.place?.name ?? board.station.name
    }

    var updatedText: String? {
        guard let snapshot else { return nil }
        // Absolute when old: the last entry stays up until iOS reloads, so "30m ago" would freeze.
        if isOld { return "as of \(USFormat.clock(snapshot.fetchedAt))" }
        return USFormat.updated(fetchedAt: snapshot.fetchedAt, now: date)
    }

    static let placeholder = TransitEntry(date: .now, resolution: .needsSetup, snapshot: nil,
                                          freshness: .live, settings: AppSettings(), source: .auto(mode: nil))
}
