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
        case .needsSetup: nil
        }
    }

    var isVacation: Bool {
        if case .vacation = resolution { return true }
        return false
    }

    /// Rows recomputed at this entry's own date, so passed trains drop off.
    func rows(size: WidgetSize) -> [BoardRow]? {
        guard let board, let snapshot else { return nil }
        return BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                                 allowedRoutes: board.allowedRoutes, size: size, now: date,
                                 label: settings.trainLabel)
    }

    /// "♥" for a saved place, "📌" for a fixed station, nothing for GPS; none when icons are hidden.
    var placeIcon: String? {
        guard settings.showPlaceIcons else { return nil }
        if board?.place != nil { return "♥" }
        if case .station = source { return "📌" }
        return nil
    }

    var title: String {
        guard let board else { return "NYC Transit" }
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
