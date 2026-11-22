import SwiftUI
import TracksideCore

/// The last 50 widget timeline calls, newest first. The gaps show how often iOS really reloads.
struct WidgetActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var entries: [WidgetLogEntry] = []

    var body: some View {
        List(Array(entries.enumerated()), id: \.offset) { _, entry in
            Text(line(entry)).font(.footnote).monospacedDigit()
        }
        .overlay {
            if entries.isEmpty { ContentUnavailableView("No widget activity yet", systemImage: "clock") }
        }
        .navigationTitle("Widget Activity")
        .onAppear(perform: reload)
        .refreshable { reload() }
    }

    private func reload() { entries = model.store.widgetLog.reversed() }

    /// "3:42 PM · medium · 110 St · fetched (1.2 s)"
    private func line(_ entry: WidgetLogEntry) -> String {
        var result = entry.path.rawValue
        if let seconds = entry.fetchSeconds { result += " (\(USFormat.seconds(seconds)))" }
        return [USFormat.clock(entry.at), entry.family, entry.station, result]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}
