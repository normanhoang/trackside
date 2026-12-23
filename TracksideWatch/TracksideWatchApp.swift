import SwiftUI
import TracksideCore

@main
struct TracksideWatchApp: App {
    @State private var sync: WatchSyncReceiver

    init() {
        // One SharedStore per process: its lock is per instance.
        let store = SharedStore.appGroup() ?? SharedStore(
            directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))
        _sync = State(initialValue: WatchSyncReceiver(store: store))
    }

    var body: some Scene {
        WindowGroup {
            // Placeholder until the List/Big screens (watch Task 6).
            Text("\(sync.placeCount) places synced")
                .multilineTextAlignment(.center)
        }
    }
}
