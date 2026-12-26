import SwiftUI
import TracksideCore

/// The last 50 widget timeline calls, newest first. The gaps show how often iOS really reloads.
struct WidgetActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var entries: [WidgetLogEntry] = []

    var body: some View {
        List(Array(entries.enumerated()), id: \.offset) { _, entry in
            Text([entry.lines.first, entry.lines.second].compactMap { $0 }.joined(separator: "\n")).font(.footnote).monospacedDigit()
        }
        .overlay {
            if entries.isEmpty { ContentUnavailableView("No widget activity yet", systemImage: "clock") }
        }
        .navigationTitle("Widget Activity")
        .onAppear(perform: reload)
        .refreshable { reload() }
    }

    private func reload() { entries = model.store.widgetLog.reversed() }
}
