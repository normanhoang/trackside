import SwiftUI
import TracksideCore

/// List ⇄ Big for one source. Opens on the view used last. Tapping a row opens Big on that row;
/// tapping anywhere else flips the view.
struct StationScreen: View {
    let source: WidgetSource
    /// W11: only the visible page fetches and asks for GPS.
    var isVisible = true
    /// Shown as a "Places" button when there's no location. Nil hides it.
    var showPlaces: (() -> Void)? = nil

    @Environment(WatchLocationService.self) private var location
    @Environment(WatchSyncReceiver.self) private var sync
    @Environment(\.scenePhase) private var scenePhase
    /// Built once on first appear, not in init: a parent redraw re-runs init.
    @State private var model: BoardModel?
    @State private var view: WatchView = .list
    @State private var selection = BigSelection()
    /// False after the app leaves the foreground, so the next activation drops the old live fix.
    /// Becoming the visible page again doesn't.
    @State private var wasActive = false

    private struct RefreshKey: Equatable {
        let phase: ScenePhase
        let isVisible: Bool
    }

    private var store: SharedStore { WatchStore.shared }

    var body: some View {
        // A ZStack, not a Group: modifiers on a Group attach to each child, so swapping the empty
        // state for the board would run onAppear and the refresh task a second time.
        ZStack {
            if let model {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    screen(model, now: context.date)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .onTapGesture { toggle(model) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            _ = loadedModel()
            if location.status == .notDetermined { location.requestPermission() }
        }
        .task(id: RefreshKey(phase: scenePhase, isVisible: isVisible)) {
            // Open and visible: reload now and every 45 s (the phone's rule), asking for a new one-shot
            // fix each time so a failed first fix is retried and a walk moves the station.
            guard scenePhase == .active, isVisible else { return }
            let model = loadedModel()
            location.refresh(clearingLive: !wasActive)
            wasActive = true
            while !Task.isCancelled {
                await model.reload(location: location)
                try? await Task.sleep(for: .seconds(45))
                location.refresh()
            }
        }
        // A fix that lands after the loop's reload: re-resolve (a fetch of the same station is reused).
        // Clearing the fix on open isn't news, so it doesn't reload.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { wasActive = false }
        }
        .onChange(of: location.live) { _, live in
            if live != nil { reload() }
        }
        .onChange(of: location.status) {
            guard isVisible else { return }
            location.refresh()
            reload()
        }
        .onChange(of: sync.applied) { reload() }
    }

    /// The model, built on first use with the last view, whichever of appear and task runs first.
    private func loadedModel() -> BoardModel {
        if let model { return model }
        let new = BoardModel(source: source, store: store)
        model = new
        view = store.watchState.lastView
        return new
    }

    /// Hidden or in the background: nothing (the refresh task reloads when the page shows again).
    private func reload() {
        guard let model, isVisible, scenePhase == .active else { return }
        Task { await model.reload(location: location) }
    }

    @ViewBuilder private func screen(_ model: BoardModel, now: Date) -> some View {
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
                boardView(model, board, vacation: vacation, snapshot: snapshot, now: now)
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
    private func boardView(_ model: BoardModel, _ board: ResolvedBoard, vacation: Bool,
                           snapshot: StationSnapshot, now: Date) -> some View {
        let station = board.station
        let freshness = FreshnessPolicy.state(fetchedAt: snapshot.fetchedAt, now: now)
        let header = BoardHeader(title: board.place?.name ?? "Nearby", station: station, meters: board.meters,
                                 walkSeconds: model.walkSeconds(to: board), locationLabel: model.locationLabel,
                                 vacation: vacation)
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
                    remembered: model.remembered, selection: $selection) { row in
                remember(row.direction, at: station, model: model)
            }
        }
    }

    private func rows(_ board: ResolvedBoard, _ snapshot: StationSnapshot, size: WidgetSize, now: Date) -> [BoardRow] {
        BoardBuilder.rows(snapshot: snapshot, station: board.station, direction: board.direction,
                          allowedRoutes: board.allowedRoutes, size: size, now: now,
                          routesByDirection: board.routesByDirection)
    }

    /// A tapped row: Big opens on it, and its direction becomes the remembered one.
    private func openBig(tapped row: BoardRow, board: ResolvedBoard, snapshot: StationSnapshot, now: Date) {
        model?.rereadRemembered()
        let bigRows = BigViewOrder.selectable(rows(board, snapshot, size: .largeWidget, now: now))
        let i = BigViewOrder.startIndex(rows: bigRows, tapped: BoardRowKey(row), remembered: model?.remembered)
        selection = BigSelection(stationID: board.station.id,
                                 key: bigRows.indices.contains(i) ? BoardRowKey(bigRows[i]) : nil, index: i)
        if let model { remember(row.direction, at: board.station, model: model) }
        setView(.big)
    }

    /// Not a row: flip List ⇄ Big. Big picks its starting row from the remembered direction.
    private func toggle(_ model: BoardModel) {
        guard case .board = model.content else { return }
        if view == .list {
            selection = BigSelection()
            // A direction picked on another screen (e.g. an opened place) counts here too.
            model.rereadRemembered()
        }
        setView(view == .list ? .big : .list)
    }

    private func setView(_ v: WatchView) {
        view = v
        var state = store.watchState
        state.lastView = v
        store.watchState = state
    }

    private func remember(_ direction: Direction, at station: Station, model: BoardModel) {
        if model.station?.id == station.id { model.remembered = direction }
        var state = store.watchState
        state.directionByStation[station.id] = direction
        store.watchState = state
    }
}
