import SwiftUI
import TracksideCore

/// One SharedStore per process: its lock is per instance.
enum WatchStore {
    static let shared = SharedStore.appGroup() ?? SharedStore(
        directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))
}

@main
struct TracksideWatchApp: App {
    @State private var sync = WatchSyncReceiver(store: WatchStore.shared)
    @State private var location = WatchLocationService(store: WatchStore.shared)

    var body: some Scene {
        WindowGroup {
            StationScreen(source: .auto(mode: nil))
                .environment(sync)
                .environment(location)
        }
    }
}
