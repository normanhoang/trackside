import SwiftUI
import WidgetKit
import TransitCore

struct RectangularView: View {
    let entry: TransitEntry

    var body: some View {
        if entry.board == nil {
            Text(entry.isVacation ? "No transit nearby" : "Open app to set up")
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(heading).font(.caption2.weight(.semibold)).lineLimit(1)
                if let rows = entry.rows(size: .rectangular) {
                    ForEach(rows.prefix(entry.isVacation ? 1 : 2), id: \.self) { row in
                        RowView(row: row, entry: entry, badgeSize: 14,
                                maxTimes: entry.settings.timeFormat == .clock ? 1 : 2)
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
        let title = [entry.placeIcon, entry.title].compactMap { $0 }.joined(separator: " ")
        return [title, entry.updatedText].compactMap { $0 }.joined(separator: " · ")
    }
}
