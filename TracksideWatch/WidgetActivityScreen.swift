import SwiftUI
import TracksideCore

/// The watch face's last 50 timeline loads, newest first, as on the phone's Widget Activity.
/// The gaps show how often watchOS really reloads; the header shows which build is installed.
struct WidgetActivityScreen: View {
    @State private var entries: [WidgetLogEntry] = []

    /// Stamped into Info.plist at build time (project.yml "Stamp commit").
    private static let build = Bundle.main.object(forInfoDictionaryKey: "TracksideCommit") as? String ?? "unknown"

    var body: some View {
        List {
            Text("Build \(Self.build)").font(.caption2).foregroundStyle(.secondary)
            if entries.isEmpty {
                Text("No widget activity yet").foregroundStyle(.secondary)
            }
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.lines.first).font(.footnote)
                    if let second = entry.lines.second {
                        Text(second).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .monospacedDigit()
            }
        }
        .navigationTitle("Widget Activity")
        .onAppear { entries = WatchStore.shared.widgetLog.reversed() }
    }
}
