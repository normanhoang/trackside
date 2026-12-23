import SwiftUI
import TracksideCore

/// What List and Big both show above and below the rows.
struct BoardHeader {
    let title: String
    let station: Station
    let meters: Double?
    let locationLabel: String?
    let vacation: Bool

    /// "300 ft", plus "near last location" before the first live fix.
    var distanceLine: String? {
        let parts = [meters.map { USFormat.distance(meters: $0) }, locationLabel].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// List: title, station, distance, up to 4 rows, freshness footer. Tapping a row opens Big on it.
struct ListView: View {
    let header: BoardHeader
    let rows: [BoardRow]
    let freshness: Freshness
    let fetchedAt: Date
    let now: Date
    let settings: AppSettings
    let onRowTap: (BoardRow) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(header.title).font(.headline).foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 0) {
                    Text(header.station.name).font(.body.weight(.semibold)).lineLimit(1)
                    if let line = header.distanceLine {
                        Text(line).font(.caption2).foregroundStyle(.secondary)
                    }
                    if header.vacation {
                        Text("No transit nearby").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                ForEach(rows, id: \.self) { row in
                    if row.route.isEmpty {
                        Text(row.label).foregroundStyle(.secondary)
                    } else {
                        Button { onRowTap(row) } label: {
                            WatchRowView(row: row, freshness: freshness, now: now, settings: settings,
                                         isRail: header.station.mode.isRail)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Updated " + USFormat.updated(fetchedAt: fetchedAt, now: now))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// One List row: badge, direction, alert marker, next time bold and the one after in gray.
/// Rail: "8:51 PM · Trk 4". Estimated: "≈" and dimmed. Expired: "--".
struct WatchRowView: View {
    let row: BoardRow
    let freshness: Freshness
    let now: Date
    let settings: AppSettings
    let isRail: Bool

    var body: some View {
        HStack(spacing: 5) {
            RouteBadge(route: row.route, colorHex: row.colorHex, size: 18)
            Text(row.label).lineLimit(1)
            if row.hasAlert && settings.showAlerts {
                Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange)
            }
            Spacer(minLength: 2)
            times.layoutPriority(1)
        }
        .font(.footnote)
    }

    @ViewBuilder private var times: some View {
        let mark = freshness.isApproximate ? "≈" : ""
        if freshness == .expired {
            Text("--").foregroundStyle(.secondary)
        } else if isRail, let time = row.times.first {
            Text(mark + USFormat.railTime(time, track: row.tracks.first ?? nil))
                .bold().monospacedDigit()
                .opacity(freshness.isApproximate ? 0.5 : 1)
        } else if let first = row.times.first {
            let rest = row.times.dropFirst().prefix(1).map { " · " + USFormat.trainTime($0, now: now) }.joined()
            Text("\(Text(mark + USFormat.trainTime(first, now: now)).bold())\(Text(rest).foregroundStyle(.secondary))")
                .monospacedDigit()
                .opacity(freshness.isApproximate ? 0.5 : 1)
        }
    }
}
