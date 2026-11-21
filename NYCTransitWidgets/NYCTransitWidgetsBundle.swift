import SwiftUI
import WidgetKit
import TransitCore

@main
struct NYCTransitWidgetsBundle: WidgetBundle {
    var body: some Widget {
        StubWidget()
    }
}

struct StubEntry: TimelineEntry {
    let date: Date
}

struct StubProvider: TimelineProvider {
    func placeholder(in context: Context) -> StubEntry { StubEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (StubEntry) -> Void) {
        completion(StubEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<StubEntry>) -> Void) {
        completion(Timeline(entries: [StubEntry(date: .now)], policy: .never))
    }
}

struct StubWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StubWidget", provider: StubProvider()) { _ in
            Text("NYC Transit")
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("NYC Transit")
        .supportedFamilies([.systemSmall])
    }
}
