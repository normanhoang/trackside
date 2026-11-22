import SwiftUI
import WidgetKit
import TracksideCore

struct MediumView: View {
    let entry: TransitEntry

    var body: some View {
        if entry.board == nil {
            MessageView(entry: entry)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HeaderView(entry: entry).font(.subheadline)
                if entry.isVacation {
                    Text("No transit nearby").font(.caption2).opacity(0.7)
                }
                if let rows = entry.rows(size: .medium) {
                    ForEach(rows.prefix(entry.isVacation ? 3 : 4), id: \.self) { row in
                        RowView(row: row, entry: entry,
                                maxTimes: entry.settings.timeFormat == .clock || entry.freshness == .clockOnly ? 2 : 3)
                    }
                    .font(.subheadline)
                } else {
                    Text("--").font(.title3.bold())
                }
                Spacer(minLength: 0)
            }
        }
    }
}
