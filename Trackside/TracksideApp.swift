import SwiftUI
import MapKit
import WidgetKit
import TracksideCore

@main
struct TracksideApp: App {
    @State private var model: AppModel
    @State private var location: LocationService

    init() {
        // One SharedStore per process: its lock is per instance.
        let model = AppModel()
        _model = State(initialValue: model)
        _location = State(initialValue: LocationService(store: model.store))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(location)
        }
    }
}

/// App-wide state over TracksideCore: the shared store, settings, saved places and station snapshots.
@Observable
final class AppModel {
    let store: SharedStore
    let catalog = StationCatalog.bundled
    private let client: TransitClient
    private static let widgetReloadInterval: TimeInterval = 60
    @ObservationIgnored private var lastWidgetReload = Date.distantPast

    var snapshots: [String: StationSnapshot] = [:]
    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            store.settings = settings
            WidgetCenter.shared.reloadAllTimelines()
            WatchSync.shared.send(store: store)
        }
    }
    private(set) var places: [SavedPlace]
    private var etaCache: [String: (seconds: TimeInterval, at: Date)] = [:]
    private(set) var etas: [String: TimeInterval] = [:]
    /// Bumped each time the app becomes active and every 45 s while it stays active,
    /// so the showing tab reloads its board.
    var activations = 0

    init() {
        let store = SharedStore.appGroup() ?? SharedStore(
            directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))
        self.store = store
        self.client = TransitClient(fetcher: URLSessionFetcher(), store: store)
        self.settings = store.settings
        self.places = store.savedPlaces
    }

    // MARK: Saved places

    func setPlaces(_ newValue: [SavedPlace]) {
        places = newValue
        store.savedPlaces = newValue
        WidgetCenter.shared.reloadAllTimelines()
        WatchSync.shared.send(store: store)
    }

    func upsert(_ place: SavedPlace) {
        var list = places
        if let i = list.firstIndex(where: { $0.id == place.id }) { list[i] = place } else { list.append(place) }
        setPlaces(list)
    }

    /// The board a saved place shows: its pinned station, pinned direction and checked routes.
    func board(for place: SavedPlace) -> ResolvedBoard? {
        switch SourceResolver.resolve(.savedPlace(place.id), location: nil, store: store,
                                      catalog: catalog, settings: settings) {
        case .board(let b): b
        default: nil
        }
    }

    // MARK: Snapshots

    func snapshot(for station: Station) -> StationSnapshot? {
        snapshots[station.id] ?? store.snapshot(stationID: station.id)
    }

    func refresh(_ stations: [Station]) async {
        let unique = Dictionary(stations.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }).values
        let client = self.client
        var savedFresh = false
        await withTaskGroup(of: (snapshot: StationSnapshot?, fetched: Bool).self) { group in
            for station in unique { group.addTask { await client.refreshOutcome(station) } }
            for await (snap, fetched) in group {
                savedFresh = savedFresh || fetched
                if let snap {
                    await MainActor.run { self.snapshots[snap.stationID] = snap }
                    await LiveActivityController.update(with: snap)
                }
            }
        }
        // Only after a save: Nearby refreshes nothing until it has a fix, and that mustn't use up the 60 s.
        if savedFresh { await MainActor.run { reloadWidgets() } }
    }

    /// At most once per 60 s, so the 45 s loop doesn't spam WidgetKit.
    private func reloadWidgets() {
        let now = Date()
        guard now.timeIntervalSince(lastWidgetReload) >= Self.widgetReloadInterval else { return }
        lastWidgetReload = now
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Walking ETA (MapKit, cached per station for 5 min)

    /// On the main actor so the `etaCache` read and write can't race (it crashed reading off-main).
    @MainActor
    func walkingETA(to station: Station, from location: CLLocation) async {
        if let cached = etaCache[station.id], Date().timeIntervalSince(cached.at) < 300 { return }
        let request = MKDirections.Request()
        request.source = MKMapItem(location: location, address: nil)
        request.destination = MKMapItem(
            location: CLLocation(latitude: station.latitude, longitude: station.longitude), address: nil)
        request.transportType = .walking
        guard let eta = try? await MKDirections(request: request).calculateETA() else { return }
        etaCache[station.id] = (eta.expectedTravelTime, Date())
        etas[station.id] = eta.expectedTravelTime
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @AppStorage("didOnboard") private var didOnboard = false
    @State private var selection: AppTab = .nearby
    @State private var showSettings = false
    @State private var askAddHome = false
    @State private var homeDraft: PlaceDraft?
    @State private var awaitingHomeFix = false
    @State private var homeCoordinate: CLLocationCoordinate2D?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                NavigationStack { content(for: tab) }
                    .tabItem { Label(tab.title, systemImage: tab.icon) }
                    .tag(tab)
            }
        }
        .preferredColorScheme(model.settings.appColor.scheme)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $homeDraft) { PlaceEditorView(draft: $0) }
        .alert("Add Home?", isPresented: $askAddHome) {
            Button("Add Home") {
                homeDraft = PlaceDraft.new(name: "Home", at: homeCoordinate, model: model)
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Save a station and direction for home so your widgets show it when you're there.")
        }
        .onAppear(perform: start)
        .onChange(of: location.status) { _, _ in handleAuthorization() }
        .onChange(of: location.location) { _, loc in
            if awaitingHomeFix, let loc { offerHome(at: loc.coordinate) }
        }
        .onChange(of: location.failed) { _, failed in
            if awaitingHomeFix, failed { offerHome(at: nil) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            location.refresh()
            model.activations += 1
            WatchSync.shared.send(store: model.store)
            Task { await LiveActivityController.endFinished() }
        }
        .task(id: scenePhase) {
            // While the app sits open, keep the visible stations fresh.
            guard scenePhase == .active else { return }
            while true {
                try? await Task.sleep(for: .seconds(45))
                guard !Task.isCancelled else { return }
                model.activations += 1
            }
        }
    }

    @ViewBuilder private func content(for tab: AppTab) -> some View {
        Group {
            switch tab {
            case .nearby: NearbyView()
            case .saved: SavedPlacesView()
            case .search: SearchView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
    }

    private func start() {
        #if DEBUG
        // Screenshot hooks: `-initialTab saved|search|nearby|settings`.
        if let raw = UserDefaults.standard.string(forKey: "initialTab") {
            if raw == "settings" { showSettings = true }
            else if let tab = AppTab(rawValue: raw) { selection = tab }
        }
        #endif
        WatchSync.shared.send(store: model.store)   // scenePhase may already be active at launch
        if location.status == .notDetermined {
            location.requestPermission()
        } else {
            handleAuthorization()
        }
    }

    private func handleAuthorization() {
        switch location.status {
        case .notDetermined:
            return
        case .denied, .restricted:
            selection = .search
        default:
            location.refresh()
        }
        // First launch: after the location prompt, offer to add Home. With permission, wait
        // for the first fix (or the 10 s timeout) so Home is never prefilled with a made-up spot.
        if !didOnboard {
            didOnboard = true
            guard model.places.isEmpty else { return }
            if location.isDenied { offerHome(at: nil) } else { awaitingHomeFix = true }
        }
    }

    private func offerHome(at coordinate: CLLocationCoordinate2D?) {
        awaitingHomeFix = false
        homeCoordinate = coordinate
        askAddHome = true
    }
}

enum AppTab: String, CaseIterable { case nearby, saved, search }

extension AppTab {
    var title: String {
        switch self {
        case .nearby: "Nearby"
        case .saved: "Saved"
        case .search: "Search"
        }
    }

    var icon: String {
        switch self {
        case .nearby: "location"
        case .saved: "heart"
        case .search: "magnifyingglass"
        }
    }
}

extension AppColor {
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .dark: .dark
        case .light: .light
        }
    }
}
