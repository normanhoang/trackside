import SwiftUI
import TracksideCore

/// Which row Big shows: the row's key (kept across refreshes), its last index, and the station
/// it belongs to (W7: a selection from another station is dropped).
struct BigSelection: Equatable {
    var stationID: String?
    var key: BoardRowKey?
    var index = 0
}

/// Big: one row in large type. The Digital Crown steps through `rows`, which are always
/// `BigViewOrder.selectable(...)`, so the "No trains" row is never one of them.
struct BigView: View {
    let header: BoardHeader
    let rows: [BoardRow]
    let freshness: Freshness
    let fetchedAt: Date
    let now: Date
    /// The station's remembered direction, for the starting row when nothing is selected yet.
    let remembered: Direction?
    @Binding var selection: BigSelection
    /// The user stopped the crown on this row.
    let onSettle: (BoardRow) -> Void

    @State private var crown: Double = 0
    /// Set by the user turning the crown, so a crown moved by a refresh is never remembered.
    @State private var userTurned = false

    private struct RowsKey: Equatable {
        let stationID: String
        let rows: [BoardRow]
    }

    var body: some View {
        HStack(spacing: 4) {
            content.frame(maxWidth: .infinity, alignment: .leading)
            if rows.count > 1 { pageDots }
        }
        .modifier(CrownModifier(enabled: rows.count > 1, crown: $crown, count: rows.count,
                                onTurn: { userTurned = true }, onIdle: settle))
        .onChange(of: RowsKey(stationID: header.station.id, rows: rows), initial: true) { _, key in
            // Same station: keep the same train (or the nearest index) after a refresh or a passed train.
            // New station, or nothing selected: start from the remembered direction.
            let i = if selection.stationID == key.stationID, let rowKey = selection.key {
                BigViewOrder.index(keeping: rowKey, previousIndex: selection.index, in: key.rows)
            } else {
                BigViewOrder.startIndex(rows: key.rows, tapped: nil, remembered: remembered)
            }
            select(i)
            crown = Double(selection.index)
            userTurned = false
        }
        .onChange(of: crown) { _, value in
            select(Int(value.rounded()))
        }
    }

    private var current: BoardRow? { rows.indices.contains(selection.index) ? rows[selection.index] : nil }

    private func select(_ i: Int) {
        let i = max(0, min(i, rows.count - 1))
        selection = BigSelection(stationID: header.station.id,
                                 key: rows.indices.contains(i) ? BoardRowKey(rows[i]) : nil, index: i)
    }

    private func settle() {
        guard userTurned else { return }
        userTurned = false
        if let current { onSettle(current) }
    }

    @ViewBuilder private var content: some View {
        let isRail = header.station.mode.isRail
        VStack(alignment: .leading, spacing: 4) {
            Text(header.station.name).font(.headline).foregroundStyle(.green).lineLimit(1)
            if header.vacation {
                Text("No transit nearby").font(.caption2).foregroundStyle(.secondary)
            }
            if let row = current {
                HStack(spacing: 5) {
                    RouteBadge(route: row.route, colorHex: row.colorHex, size: 20)
                    Text(row.label).lineLimit(1)
                }
                let big = WatchFormat.bigTime(row, isRail: isRail, now: now)
                let mark = freshness.isApproximate ? "≈" : ""
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(freshness == .expired ? "--" : mark + big.value)
                        .font(.system(size: 52, weight: .bold))
                        .minimumScaleFactor(0.5)
                    if freshness != .expired {
                        Text(big.unit).font(.title3.weight(.semibold))
                    }
                }
                .monospacedDigit()
                .lineLimit(1)
                .opacity(freshness.isApproximate ? 0.5 : 1)
                if freshness != .expired, let then = WatchFormat.thenLine(row, isRail: isRail, now: now) {
                    Text(then).foregroundStyle(.secondary)
                }
            } else {
                // W10: old data that ran out of trains is "--", not "No trains".
                Text(freshness.canClaimNoTrains ? "No trains" : "--").font(.title3).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(footer).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private var footer: String {
        [header.distanceLine, "updated " + USFormat.updated(fetchedAt: fetchedAt, now: now)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var pageDots: some View {
        VStack(spacing: 4) {
            ForEach(rows.indices, id: \.self) { i in
                Circle()
                    .fill(i == selection.index ? Color.white : Color.gray.opacity(0.5))
                    .frame(width: 5, height: 5)
            }
        }
    }
}

/// The crown only when there's more than one row to step through.
private struct CrownModifier: ViewModifier {
    let enabled: Bool
    @Binding var crown: Double
    let count: Int
    /// Called for crown input from the user (not for programmatic changes to `crown`).
    let onTurn: () -> Void
    let onIdle: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .focusable()
                .digitalCrownRotation(detent: $crown, from: 0, through: Double(count - 1), by: 1,
                                      sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true,
                                      onChange: { _ in onTurn() }, onIdle: onIdle)
        } else {
            content
        }
    }
}
