import SwiftUI
import MapKit
import WidgetKit
import TransitCore

@main
struct NYCTransitApp: App {
    @State private var model = AppModel()
    @State private var location = LocationService()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(location)
        }
    }
}

/// App-wide state over TransitCore: the shared store, settings, saved places and station snapshots.
@Observable
final class AppModel {
    let store: SharedStore
    let catalog = StationCatalog.bundled
    private let client: TransitClient

    var snapshots: [String: StationSnapshot] = [:]
    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            store.settings = settings
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    private(set) var places: [SavedPlace]
    private var etaCache: [String: (seconds: TimeInterval, at: Date)] = [:]
    private(set) var etas: [String: TimeInterval] = [:]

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
        await withTaskGroup(of: StationSnapshot?.self) { group in
            for station in unique { group.addTask { await client.refresh(station) } }
            for await snap in group {
                if let snap { await MainActor.run { self.snapshots[snap.stationID] = snap } }
            }
        }
    }

    // MARK: Walking ETA (MapKit, cached per station for 5 min)

    func walkingETA(to station: Station, from location: CLLocation) async {
        if let cached = etaCache[station.id], Date().timeIntervalSince(cached.at) < 300 { return }
        let request = MKDirections.Request()
        request.source = MKMapItem(location: location, address: nil)
        request.destination = MKMapItem(
            location: CLLocation(latitude: station.latitude, longitude: station.longitude), address: nil)
        request.transportType = .walking
        guard let eta = try? await MKDirections(request: request).calculateETA() else { return }
        await MainActor.run {
            etaCache[station.id] = (eta.expectedTravelTime, Date())
            etas[station.id] = eta.expectedTravelTime
        }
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

    var body: some View {
        TabView(selection: $selection) {
            ForEach(model.settings.tabs, id: \.self) { tab in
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
                homeDraft = PlaceDraft.new(name: "Home", at: location.location?.coordinate, model: model)
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Pin a station and direction for home so your widgets show it when you're there.")
        }
        .onAppear(perform: start)
        .onChange(of: location.status) { _, _ in handleAuthorization() }
        .onChange(of: model.settings.tabs) { _, tabs in
            if !tabs.contains(selection), let first = tabs.first { selection = first }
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
        if !model.settings.tabs.contains(selection), let first = model.settings.tabs.first { selection = first }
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
            if model.settings.tabs.contains(.search) { selection = .search }
        default:
            location.refresh()
        }
        // First launch: after the location prompt, offer to add Home.
        if !didOnboard {
            didOnboard = true
            if model.places.isEmpty { askAddHome = true }
        }
    }
}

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
