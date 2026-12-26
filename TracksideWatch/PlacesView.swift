import SwiftUI
import TracksideCore

/// The saved places synced from the phone, each with its station's next train.
@MainActor
@Observable
final class PlacesModel {
    struct Card: Identifiable {
        let place: SavedPlace
        /// The place's pinned station, direction and checked routes; nil if its station is unknown.
        let board: ResolvedBoard?
        var id: UUID { place.id }
    }

    private let store: SharedStore
    private let client: TransitClient
    private(set) var cards: [Card] = []
    private(set) var snapshots: [String: StationSnapshot] = [:]
    private(set) var settings: AppSettings

    init(store: SharedStore) {
        self.store = store
        self.client = TransitClient(fetcher: URLSessionFetcher(), store: store)
        self.settings = store.settings
        load()
    }

    /// Places, settings and stored snapshots, without fetching.
    private func load() {
        settings = store.settings
        cards = store.savedPlaces.map { place in
            let board: ResolvedBoard? = switch SourceResolver.resolve(.savedPlace(place.id), location: nil,
                                                                      store: store, catalog: .bundled,
                                                                      settings: settings) {
            case .board(let b): b
            default: nil
            }
            return Card(place: place, board: board)
        }
        // The store's copy wins when it's newer (e.g. an opened place or Nearby fetched it since).
        for station in stations { keepNewer(store.snapshot(stationID: station.id)) }
    }

    /// Keeps `snapshot` only if it's newer than the one in memory for its station.
    private func keepNewer(_ snapshot: StationSnapshot?) {
        guard let snapshot else { return }
        if let current = snapshots[snapshot.stationID], current.fetchedAt >= snapshot.fetchedAt { return }
        snapshots[snapshot.stationID] = snapshot
    }

    private var stations: [Station] {
        Dictionary(cards.compactMap(\.board?.station).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            .values.map { $0 }
    }

    func reload() async {
        load()
        let client = self.client
        let now = Date()
        // Data under 30 s old is reused, not refetched (BoardModel's rule).
        let due = stations.filter { station in
            snapshots[station.id].map { now.timeIntervalSince($0.fetchedAt) >= BoardModel.reuseWithin } ?? true
        }
        await withTaskGroup(of: StationSnapshot?.self) { group in
            for station in due { group.addTask { await client.refresh(station) } }
            for await snapshot in group { keepNewer(snapshot) }
        }
    }
}

/// Places page: one card per saved place. Tapping a card opens it in List/Big (whichever was used last).
struct PlacesView: View {
    let model: PlacesModel
    /// W11: only the visible page fetches.
    var isVisible = true

    @Environment(WatchSyncReceiver.self) private var sync
    @Environment(\.scenePhase) private var scenePhase
    @State private var path: [Route] = []

    /// What the Places stack can push: a place's board, or the watch face's Widget Activity.
    private enum Route: Hashable { case place(UUID), widgetActivity }

    private struct RefreshKey: Equatable {
        let phase: ScenePhase
        let showingList: Bool
        let isVisible: Bool
    }

    var body: some View {
        NavigationStack(path: $path) {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                List {
                    if model.cards.isEmpty {
                        Text("Add places in Trackside on your iPhone.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(model.cards) { card in
                        NavigationLink(value: Route.place(card.place.id)) {
                            PlaceCard(card: card, snapshot: card.board.flatMap { model.snapshots[$0.station.id] },
                                      settings: model.settings, now: context.date)
                        }
                    }
                    NavigationLink(value: Route.widgetActivity) {
                        Text("Widget Activity").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Places")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .place(let id): StationScreen(source: .savedPlace(id), isVisible: isVisible)
                case .widgetActivity: WidgetActivityScreen()
                }
            }
        }
        // Refresh while the list itself shows on the visible page (an open place refreshes its own
        // board): now and every 45 s.
        .task(id: RefreshKey(phase: scenePhase, showingList: path.isEmpty, isVisible: isVisible)) {
            guard scenePhase == .active, path.isEmpty, isVisible else { return }
            while !Task.isCancelled {
                await model.reload()
                try? await Task.sleep(for: .seconds(45))
            }
        }
        .onChange(of: sync.applied) {
            guard isVisible, path.isEmpty, scenePhase == .active else { return }
            Task { await model.reload() }
        }
        #if DEBUG
        .onAppear {
            // Screenshot hooks: `-openPlace N` opens the Nth place once; `-openWidgetActivity 1` opens Widget Activity.
            let i = UserDefaults.standard.integer(forKey: "openPlace") - 1
            if model.cards.indices.contains(i), path.isEmpty {
                path = [.place(model.cards[i].place.id)]
                UserDefaults.standard.removeObject(forKey: "openPlace")
            }
            if UserDefaults.standard.bool(forKey: "openWidgetActivity"), path.isEmpty {
                path = [.widgetActivity]
                UserDefaults.standard.removeObject(forKey: "openWidgetActivity")
            }
        }
        #endif
    }
}

/// "♥ Name · Station", then the station's next train: badge, direction and minutes, or for rail
/// the clock time and track. Estimated: "≈" and dimmed. Expired or no data: "--".
private struct PlaceCard: View {
    let card: PlacesModel.Card
    let snapshot: StationSnapshot?
    let settings: AppSettings
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.footnote.weight(.semibold)).lineLimit(1)
            row.font(.footnote)
        }
        .padding(.vertical, 2)
    }

    private var title: String {
        let icon = settings.showPlaceIcons ? "♥ " : ""
        guard let station = card.board?.station else { return icon + card.place.name }
        return "\(icon)\(card.place.name) · \(station.name)"
    }

    @ViewBuilder private var row: some View {
        if let board = card.board, let snapshot {
            let freshness = FreshnessPolicy.state(fetchedAt: snapshot.fetchedAt, now: now)
            let first = BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                                          allowedRoutes: board.allowedRoutes, size: .circular, now: now,
                                          routesByDirection: board.routesByDirection).first
            if let first, !first.route.isEmpty {
                trainRow(first, isRail: board.station.mode.isRail, freshness: freshness)
            } else {
                // W10: "No trains" only when the data is fresh enough to say so.
                Text(freshness.canClaimNoTrains ? "No trains" : "--").foregroundStyle(.secondary)
            }
        } else {
            Text("--").foregroundStyle(.secondary)
        }
    }

    private func trainRow(_ row: BoardRow, isRail: Bool, freshness: Freshness) -> some View {
        HStack(spacing: 5) {
            RouteBadge(route: row.route, colorHex: row.colorHex, size: 18)
            if !isRail { Text(row.label).lineLimit(1) }
            Spacer(minLength: 2)
            Group {
                if freshness == .expired || row.times.isEmpty {
                    Text("--")
                } else {
                    let mark = freshness.isApproximate ? "≈" : ""
                    let time = row.times[0]
                    Text(mark + (isRail ? USFormat.railTime(time, track: row.tracks.first ?? nil)
                                        : USFormat.trainTime(time, now: now)))
                }
            }
            .bold().monospacedDigit().lineLimit(1)
            .opacity(freshness.isApproximate ? 0.5 : 1)
        }
    }
}
