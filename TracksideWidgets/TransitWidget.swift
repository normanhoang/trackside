import SwiftUI
import WidgetKit
import TracksideCore

struct TransitWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "TransitWidget", intent: TransitConfigIntent.self,
                               provider: TransitProvider()) { entry in
            TransitWidgetView(entry: entry)
        }
        .configurationDisplayName("Trains")
        .description("Live subway, PATH, LIRR and Metro-North times for a saved place or the nearest station.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular])
    }
}

struct TransitWidgetView: View {
    let entry: TransitEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            CircularView(entry: entry)
                .containerBackground(for: .widget) { AccessoryWidgetBackground() }
        case .accessoryRectangular:
            RectangularView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        case .systemMedium:
            MediumView(entry: entry).homeScreenStyle(entry.settings)
        case .systemLarge:
            MediumView(entry: entry, size: .largeWidget).homeScreenStyle(entry.settings)
        default:
            SmallView(entry: entry).homeScreenStyle(entry.settings)
        }
    }
}

extension View {
    /// The user's widget color as background, with readable text on it.
    func homeScreenStyle(_ settings: AppSettings) -> some View {
        let swatch = WidgetPalette[settings.widgetColorID]
        return foregroundStyle(swatch.darkText ? Color.black : Color.white)
            .containerBackground(swatch.color, for: .widget)
    }
}

// MARK: - Shared pieces

/// Badge, ⚠︎ (when alerts are on), label, then the times. A "No trains" row is just its label.
struct RowView: View {
    let row: BoardRow
    let entry: TransitEntry
    var badgeSize: CGFloat = 20
    var maxTimes = 3

    var body: some View {
        HStack(spacing: 6) {
            if row.route.isEmpty {
                Text(row.label).opacity(0.7)
                Spacer(minLength: 0)
            } else {
                RouteBadge(route: row.route, colorHex: row.colorHex, size: badgeSize)
                if row.hasAlert && entry.settings.showAlerts {
                    Text("⚠︎").foregroundStyle(.yellow)
                }
                Text(row.label).lineLimit(1)
                Spacer(minLength: 4)
                if entry.isRail {
                    // One train per row; the label truncates before the time does.
                    RailTimeView(row: row, entry: entry).layoutPriority(1)
                } else {
                    TimesView(times: Array(row.times.prefix(maxTimes)), entry: entry)
                        .layoutPriority(entry.freshness == .clockOnly ? 1 : 0)   // never cut a clock time
                }
            }
        }
        .lineLimit(1)
    }
}

/// First time bold, the rest after " · ". Estimated: ≈ and half opacity. Clock only: the same, as
/// "8:51" instead of minutes. Expired: every time is "--".
struct TimesView: View {
    let times: [Date]
    let entry: TransitEntry

    var body: some View {
        let texts = times.map { time -> String in
            switch entry.freshness {
            case .expired: "--"
            case .clockOnly: USFormat.shortClock(time)
            case .live, .estimated: USFormat.trainTime(time, now: entry.date)
            }
        }
        HStack(spacing: 0) {
            if let first = texts.first {
                Text((entry.freshness.isApproximate ? "≈" : "") + first).fontWeight(.bold)
            }
            if texts.count > 1 {
                Text(" · " + texts.dropFirst().joined(separator: " · ")).opacity(0.65)
            }
        }
        .monospacedDigit()
        .opacity(entry.freshness.isApproximate ? 0.5 : 1)
    }
}

/// Railroad row time: "8:51 PM · Trk 4" (or no track), ignoring Time format. Estimated or clock only: ≈ and
/// half opacity. Expired: "--".
struct RailTimeView: View {
    let row: BoardRow
    let entry: TransitEntry

    var body: some View {
        if let time = row.times.first {
            Text(entry.freshness == .expired ? "--"
                 : (entry.freshness.isApproximate ? "≈" : "") + USFormat.railTime(time, track: row.tracks.first ?? nil))
                .fontWeight(.bold)
                .monospacedDigit()
                .opacity(entry.freshness.isApproximate ? 0.5 : 1)
        }
    }
}

/// ➤/♥ + title, the "updated" text, and ↻.
struct HeaderView: View {
    let entry: TransitEntry
    var showUpdated = true
    var refresh: RefreshMode = .own

    var body: some View {
        HStack(spacing: 4) {
            if let icon = entry.placeIcon { Text(icon) }
            Text(entry.title).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 4)
            if showUpdated, let updated = entry.updatedText {
                Text(updated).font(.caption2).opacity(0.7).lineLimit(1)
                    .layoutPriority(1)   // a long title truncates before the age does
            }
            switch refresh {
            case .own: RefreshButton(entry: entry)
            case .alsoRefreshing(let other): RefreshButton(entry: entry, also: other)
            case .none: EmptyView()
            }
        }
    }
}

/// Which ↻ a header shows. Nearest Two puts one ↻ on top that refetches both halves, and none below.
enum RefreshMode {
    case own
    case alsoRefreshing(TransitEntry)
    case none
}

struct RefreshButton: View {
    let entry: TransitEntry
    var also: TransitEntry? = nil

    var body: some View {
        Button(intent: RefreshIntent(stationID: entry.board?.station.id,
                                     otherStationID: also?.board?.station.id)) {
            Image(systemName: "arrow.clockwise").font(.caption.weight(.semibold))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Refresh")
    }
}

/// "Open Trackside to find nearby stations" / "Place deleted…", "No transit nearby" when vacation mode has no fallback place,
/// or "Turn on <system> in Settings" for an Auto widget whose system is off.
struct MessageView: View {
    let entry: TransitEntry

    var body: some View {
        VStack(spacing: 6) {
            Text(entry.message)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            if entry.isVacation, entry.board == nil {
                RefreshButton(entry: entry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
