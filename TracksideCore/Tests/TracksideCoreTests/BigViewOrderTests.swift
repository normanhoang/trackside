import Foundation
import Testing
@testable import TracksideCore

private func row(_ route: String, _ direction: Direction, _ label: String) -> BoardRow {
    BoardRow(route: route, direction: direction, label: label, times: [], hasAlert: false, colorHex: nil)
}

private let rows = [
    row("3", .north, "Uptown"),
    row("2", .south, "Downtown"),
    row("3", .south, "Downtown"),
]

@Suite struct BigViewOrderTests {
    @Test func tappedWins() {
        let i = BigViewOrder.startIndex(rows: rows, tapped: BoardRowKey(rows[2]), remembered: .north)
        #expect(i == 2)
    }

    @Test func rememberedDirection() {
        #expect(BigViewOrder.startIndex(rows: rows, tapped: nil, remembered: .south) == 1)
    }

    @Test func nothingRemembered() {
        #expect(BigViewOrder.startIndex(rows: rows, tapped: nil, remembered: nil) == 0)
    }

    @Test func rememberedDirectionWithNoRowsStartsAtZero() {
        let north = [row("3", .north, "Uptown"), row("2", .north, "Uptown")]
        #expect(BigViewOrder.startIndex(rows: north, tapped: nil, remembered: .south) == 0)
    }

    @Test func noTrainsRowIsNotSelectable() {
        let none = [BoardRow(route: "", direction: .north, label: "No trains", times: [], hasAlert: false, colorHex: nil)]
        #expect(BigViewOrder.selectable(none).isEmpty)
    }

    @Test func keepsSelectionAcrossRefresh() {
        let key = BoardRowKey(rows[1])
        let refreshed = [rows[1], rows[0], rows[2]]
        #expect(BigViewOrder.index(keeping: key, previousIndex: 1, in: refreshed) == 0)
    }

    @Test func selectionGoneClamps() {
        let key = BoardRowKey(row("A", .south, "Downtown"))
        #expect(BigViewOrder.index(keeping: key, previousIndex: 5, in: Array(rows.prefix(2))) == 1)
        #expect(BigViewOrder.index(keeping: key, previousIndex: 5, in: []) == 0)
    }
}
