import SwiftUI
import WidgetKit
import TracksideCore

struct SmallView: View {
    let entry: TransitEntry

    var body: some View {
        if entry.board == nil {
            MessageView(entry: entry)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                if entry.isVacation {
                    Text("No transit nearby").font(.caption2).opacity(0.7)
                }
                HStack(spacing: 4) {
                    if let icon = entry.placeIcon { Text(icon) }
                    Text(entry.title).fontWeight(.semibold).lineLimit(1)
                }
                .font(.subheadline)
                if let rows = entry.rows(size: .small) {
                    ForEach(rows.prefix(entry.isVacation ? 2 : 3), id: \.self) { row in
                        RowView(row: row, entry: entry, badgeSize: 18, maxTimes: 1)
                    }
                    .font(.caption)
                } else {
                    Text("--").font(.title3.bold())
                }
                Spacer(minLength: 0)
                HStack {
                    if let updated = entry.updatedText {
                        Text(updated).font(.caption2).opacity(0.7)
                    }
                    Spacer(minLength: 0)
                    RefreshButton(entry: entry)
                }
            }
        }
    }
}
