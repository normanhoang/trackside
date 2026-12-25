import SwiftUI
import TracksideCore

/// One SharedStore per process: its lock is per instance.
enum WatchStore {
    static let shared = SharedStore.appGroup() ?? SharedStore(
        directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))
}

enum WatchPage: Hashable { case nearby, places }

@main
struct TracksideWatchApp: App {
    @State private var sync = WatchSyncReceiver(store: WatchStore.shared)
    @State private var location = WatchLocationService(store: WatchStore.shared)
    @State private var places = PlacesModel(store: WatchStore.shared)
    @State private var page: WatchPage = .nearby
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // Screenshot hook: `-watchPage places` opens on the Places page.
        if UserDefaults.standard.string(forKey: "watchPage") == "places" { _page = State(initialValue: .places) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            // Swipe sideways: Nearby, then Places.
            TabView(selection: $page) {
                StationScreen(source: .auto(mode: nil), isVisible: page == .nearby, showPlaces: { page = .places })
                    .tag(WatchPage.nearby)
                PlacesView(model: places, isVisible: page == .places)
                    .tag(WatchPage.places)
            }
            .tabViewStyle(.page)
            .environment(sync)
            .environment(location)
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .active { location.appBecameActive() } else { location.appLeftForeground() }
            }
        }
    }
}
