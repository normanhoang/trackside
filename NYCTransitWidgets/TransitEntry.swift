import WidgetKit
import TransitCore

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
        case .board, .needsSetup: "Open app to set up"
        }
    }

    /// Rows recomputed at this entry's own date, so passed trains drop off.
    func rows(size: WidgetSize) -> [BoardRow]? {
        guard let board, let snapshot else { return nil }
        return BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                                 allowedRoutes: board.allowedRoutes, size: size, now: date,
                                 label: settings.trainLabel)
    }

    /// Where the widget's station comes from: "➤" Auto (even when Auto picked a saved place),
    /// "♥" a chosen saved place, "📌" a chosen station; none when icons are hidden.
    var placeIcon: String? {
        guard settings.showPlaceIcons else { return nil }
        switch source {
        case .auto: return "➤"
        case .savedPlace: return "♥"
        case .station: return "📌"
        }
    }

    var title: String {
        guard let board else { return "NYC Transit Core" }
        return board.place?.name ?? board.station.name
    }

    var updatedText: String? {
        guard let snapshot else { return nil }
        let text = USFormat.updated(fetchedAt: snapshot.fetchedAt, now: date, format: settings.updatedFormat)
        return settings.updatedFormat == .exact ? "as of \(text)" : text
    }

    static let placeholder = TransitEntry(date: .now, resolution: .needsSetup, snapshot: nil,
                                          freshness: .live, settings: AppSettings(), source: .auto(mode: nil))
}
