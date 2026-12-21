import Foundation

/// Identifies a board row across refreshes (its times change; its route, direction and label don't).
public struct BoardRowKey: Hashable, Sendable {
    public let route: String
    public let direction: Direction
    public let label: String

    public init(_ row: BoardRow) {
        route = row.route
        direction = row.direction
        label = row.label
    }
}

/// Which row the watch's Big view shows. Callers pass `selectable(rows)` to the index functions.
public enum BigViewOrder {
    /// The rows the Digital Crown steps through: drops the "No trains" placeholder (empty route).
    public static func selectable(_ rows: [BoardRow]) -> [BoardRow] {
        rows.filter { $0.route != "" }
    }

    /// The tapped row if present, else the first row in the remembered direction, else 0.
    public static func startIndex(rows: [BoardRow], tapped: BoardRowKey?, remembered: Direction?) -> Int {
        if let tapped, let i = rows.firstIndex(where: { BoardRowKey($0) == tapped }) { return i }
        if let remembered, let i = rows.firstIndex(where: { $0.direction == remembered }) { return i }
        return 0
    }

    /// The row's new index after a refresh; if it's gone, the previous index clamped to the rows (0 when empty).
    public static func index(keeping key: BoardRowKey, previousIndex: Int, in rows: [BoardRow]) -> Int {
        if let i = rows.firstIndex(where: { BoardRowKey($0) == key }) { return i }
        return max(0, min(previousIndex, rows.count - 1))
    }
}
