import SwiftUI
import WidgetKit
import TracksideCore

struct RectangularView: View {
    let entry: TransitEntry

    var body: some View {
        if entry.board == nil {
            Text(entry.message)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 0) {
                    Text(heading)
                    // A long station name truncates before the age does.
                    if let updated = entry.updatedText { Text(" · " + updated).layoutPriority(1) }
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                if let rows = entry.rows(size: .rectangular) {
                    ForEach(rows.prefix(entry.isVacation ? 1 : 2), id: \.self) { row in
                        RowView(row: row, entry: entry, badgeSize: 14,
                                maxTimes: entry.settings.timeFormat == .clock || entry.freshness == .clockOnly ? 1 : 2)
                    }
                    .font(.caption)
                } else {
                    Text("--").font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var heading: String {
        if entry.isVacation { return "No transit nearby" }
        return [entry.placeIcon, entry.title].compactMap { $0 }.joined(separator: " ")
    }
}
