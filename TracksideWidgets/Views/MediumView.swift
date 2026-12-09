import SwiftUI
import WidgetKit
import TracksideCore

/// Medium and Large Home Screen widgets: the same layout, 4 or 8 rows.
struct MediumView: View {
    let entry: TransitEntry
    var size: WidgetSize = .medium
    var refresh: RefreshMode = .own

    private var maxRows: Int { size == .largeWidget ? 8 : 4 }

    var body: some View {
        if entry.board == nil {
            MessageView(entry: entry)
        } else {
            VStack(alignment: .leading, spacing: size == .largeWidget ? 10 : 6) {
                HeaderView(entry: entry, refresh: refresh).font(.subheadline)
                if entry.isVacation {
                    Text("No transit nearby").font(.caption2).opacity(0.7)
                }
                if let rows = entry.rows(size: size) {
                    ForEach(rows.prefix(entry.isVacation ? maxRows - 1 : maxRows), id: \.self) { row in
                        RowView(row: row, entry: entry,
                                maxTimes: entry.freshness == .clockOnly ? 2 : 3)
                    }
                    .font(.subheadline)
                } else {
                    Text("--").font(.title3.bold())
                }
                Spacer(minLength: 0)
            }
            // Top-anchored: at big text sizes extra rows fall off the bottom, never the header.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
