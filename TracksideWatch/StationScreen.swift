import SwiftUI
import TracksideCore

/// List ⇄ Big for one source. Opens on the view used last. Tapping a row opens Big on that row;
/// tapping anywhere else flips the view.
struct StationScreen: View {
    let source: WidgetSource
    /// Shown as a "Places" button when there's no location. Nil hides it.
    var showPlaces: (() -> Void)? = nil

    @Environment(WatchLocationService.self) private var location
    @Environment(WatchSyncReceiver.self) private var sync
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: BoardModel
    @State private var view: WatchView
    @State private var selection = BigSelection()

    init(source: WidgetSource, showPlaces: (() -> Void)? = nil) {
        self.source = source
        self.showPlaces = showPlaces
        _model = State(initialValue: BoardModel(source: source, store: WatchStore.shared))
        _view = State(initialValue: WatchStore.shared.watchState.lastView)
    }

    private var store: SharedStore { model.store }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            screen(now: context.date)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggle)
        }
        .onAppear {
            if location.status == .notDetermined { location.requestPermission() }
        }
        .task(id: scenePhase) {
            // Open: reload now and every 45 s (the phone's rule), asking for a new one-shot fix each
            // time so a failed first fix is retried and a walk moves the station.
            guard scenePhase == .active else { return }
            location.refresh(clearingLive: true)
            while !Task.isCancelled {
                await model.reload(location: location)
                try? await Task.sleep(for: .seconds(45))
                location.refresh()
            }
        }
        .onChange(of: location.live) { reload() }
        .onChange(of: location.status) {
            location.refresh()
            reload()
        }
        .onChange(of: sync.applied) { reload() }
    }

    private func reload() {
        Task { await model.reload(location: location) }
    }

    @ViewBuilder private func screen(now: Date) -> some View {
        switch model.content {
        case .locating:
            noLocation("Locating…")
        case .denied:
            noLocation("Allow Location for Trackside in Settings to see nearby trains.")
        case .message(let text):
            Text(text).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .board(let board, let vacation):
            if let snapshot = model.snapshot {
                boardView(board, vacation: vacation, snapshot: snapshot, now: now)
            } else {
                Text("Loading…").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func noLocation(_ text: String) -> some View {
        VStack(spacing: 8) {
            Text(text).multilineTextAlignment(.center)
            if let showPlaces {
                Button("Places", action: showPlaces)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func boardView(_ board: ResolvedBoard, vacation: Bool, snapshot: StationSnapshot, now: Date) -> some View {
        let station = board.station
        let freshness = FreshnessPolicy.state(fetchedAt: snapshot.fetchedAt, now: now)
        let header = BoardHeader(title: title(board), station: station, meters: board.meters,
                                 locationLabel: model.locationLabel, vacation: vacation)
        switch view {
        case .list:
            ListView(header: header, rows: rows(board, snapshot, size: .medium, now: now), freshness: freshness,
                     fetchedAt: snapshot.fetchedAt, now: now, settings: model.settings) { row in
                openBig(tapped: row, board: board, snapshot: snapshot, now: now)
            }
        case .big:
            BigView(header: header,
                    rows: BigViewOrder.selectable(rows(board, snapshot, size: .largeWidget, now: now)),
                    freshness: freshness, fetchedAt: snapshot.fetchedAt, now: now,
                    remembered: store.watchState.directionByStation[station.id],
                    selection: $selection) { row in
                remember(row.direction, at: station)
            }
        }
    }

    /// "Nearby", or the place's name when Auto picked a saved place (or this is a place's screen).
    private func title(_ board: ResolvedBoard) -> String {
        board.place?.name ?? "Nearby"
    }

    private func rows(_ board: ResolvedBoard, _ snapshot: StationSnapshot, size: WidgetSize, now: Date) -> [BoardRow] {
        BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                          allowedRoutes: board.allowedRoutes, size: size, now: now,
                          routesByDirection: board.routesByDirection)
    }

    /// A tapped row: Big opens on it, and its direction becomes the remembered one.
    private func openBig(tapped row: BoardRow, board: ResolvedBoard, snapshot: StationSnapshot, now: Date) {
        let bigRows = BigViewOrder.selectable(rows(board, snapshot, size: .largeWidget, now: now))
        let i = BigViewOrder.startIndex(rows: bigRows, tapped: BoardRowKey(row),
                                        remembered: store.watchState.directionByStation[board.station.id])
        selection = BigSelection(key: bigRows.indices.contains(i) ? BoardRowKey(bigRows[i]) : nil, index: i)
        remember(row.direction, at: board.station)
        setView(.big)
    }

    /// Not a row: flip List ⇄ Big. Big picks its starting row from the remembered direction.
    private func toggle() {
        guard case .board = model.content else { return }
        if view == .list { selection = BigSelection() }
        setView(view == .list ? .big : .list)
    }

    private func setView(_ v: WatchView) {
        view = v
        var state = store.watchState
        state.lastView = v
        store.watchState = state
    }

    private func remember(_ direction: Direction, at station: Station) {
        var state = store.watchState
        state.directionByStation[station.id] = direction
        store.watchState = state
    }
}
