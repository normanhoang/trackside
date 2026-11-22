import SwiftUI
import WidgetKit
import TracksideCore

/// The single soonest train: badge, big minutes, "min". Railroads: badge + clock time ("8:51").
struct CircularView: View {
    let entry: TransitEntry

    var body: some View {
        if entry.board == nil {
            Image(systemName: entry.isVacation ? "location.slash" : "gearshape")
                .font(.title2)
                .accessibilityLabel(entry.message)
        } else if let row = entry.rows(size: .circular)?.first, let time = row.times.first {
            VStack(spacing: 0) {
                RouteBadge(route: row.route, colorHex: row.colorHex, size: 14)
                Text(bigText(time))
                    .font(.system(size: 20, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .opacity(entry.freshness == .estimated ? 0.5 : 1)
                if !entry.isRail && entry.settings.timeFormat != .clock {
                    Text("min").font(.system(size: 10))
                }
            }
        } else {
            Text(entry.snapshot == nil ? "--" : "None").font(.caption.weight(.semibold))
        }
    }

    private func bigText(_ time: Date) -> String {
        if entry.freshness == .expired { return "--" }
        let prefix = entry.freshness == .estimated ? "≈" : ""
        if entry.isRail { return prefix + USFormat.shortClock(time) }   // "8:51": departure clock time
        if entry.settings.timeFormat == .clock {
            return prefix + USFormat.trainTime(time, now: entry.date, format: .clock)
        }
        return prefix + USFormat.trainTime(time, now: entry.date, format: .numberOnly)
    }
}
