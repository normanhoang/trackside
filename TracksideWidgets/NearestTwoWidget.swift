import SwiftUI
import WidgetKit
import TracksideCore

/// Large only: the Auto board on top, Auto (2nd closest) below. Nothing to configure.
struct NearestTwoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NearestTwoWidget", provider: NearestTwoProvider()) { entry in
            NearestTwoView(entry: entry)
        }
        .configurationDisplayName("Nearest Two")
        .description("Closest and 2nd-closest stations, stacked.")
        .supportedFamilies([.systemLarge])
    }
}

struct NearestTwoEntry: TimelineEntry {
    let date: Date
    let top: TransitEntry
    let bottom: TransitEntry
}

struct NearestTwoProvider: TimelineProvider {
    func placeholder(in context: Context) -> NearestTwoEntry {
        NearestTwoEntry(date: .now, top: .placeholder, bottom: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (NearestTwoEntry) -> Void) {
        Task {
            let top = await WidgetLoader.load(source: .auto(mode: nil)).entries.first ?? .placeholder
            let bottom = await WidgetLoader.load(source: .autoSecond).entries.first ?? .placeholder
            completion(NearestTwoEntry(date: .now, top: top, bottom: bottom))
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<NearestTwoEntry>) -> Void) {
        Task {
            let log = WidgetLoader.logger(family: context.family.logName)
            // Top first: its autoShown write must land before 2nd closest resolves.
            let top = await WidgetLoader.load(source: .auto(mode: nil), recordAutoShown: true, log: log)
            let bottom = await WidgetLoader.load(source: .autoSecond, log: log)
            completion(Timeline(entries: Self.merge(top.entries, bottom.entries),
                                policy: .after(min(top.reload, bottom.reload))))
        }
    }

    /// One entry at every date either half has; each half shows its latest entry at or before that date.
    static func merge(_ top: [TransitEntry], _ bottom: [TransitEntry]) -> [NearestTwoEntry] {
        func at(_ date: Date, _ entries: [TransitEntry]) -> TransitEntry {
            entries.last { $0.date <= date } ?? entries.first ?? .placeholder
        }
        let dates = Set(top.map(\.date) + bottom.map(\.date)).sorted()
        return dates.map { NearestTwoEntry(date: $0, top: at($0, top), bottom: at($0, bottom)) }
    }
}

struct NearestTwoView: View {
    let entry: NearestTwoEntry

    var body: some View {
        VStack(spacing: 0) {
            // One ↻ for both: on top, refetching both stations. If the top has no header (a message instead), the
            // bottom keeps its own ↻.
            MediumView(entry: entry.top, refresh: .alsoRefreshing(entry.bottom))
            Divider().opacity(0.4).padding(.vertical, 8)
            MediumView(entry: entry.bottom, refresh: entry.top.board == nil ? .own : .none)
        }
        .homeScreenStyle(entry.top.settings)
    }
}
