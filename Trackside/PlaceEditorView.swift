import SwiftUI
import MapKit
import TracksideCore

/// Editable copy of a SavedPlace. No per-place radius: the global "Favorites first within" setting governs.
struct PlaceDraft: Identifiable {
    let id: UUID
    var name: String
    /// nil until there is a real spot: a location fix, a chosen station or the user's pin.
    var coordinate: CLLocationCoordinate2D?
    var stationID: String?
    /// Directions shown on the board, and the routes hidden in each.
    var directions: Set<Direction>
    var hiddenNorth: Set<String>
    var hiddenSouth: Set<String>
    /// The route list being edited (UI only, not saved).
    var viewing: Direction = .north

    init(_ place: SavedPlace) {
        id = place.id
        name = place.name
        coordinate = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        stationID = place.stationID
        directions = place.directions
        hiddenNorth = place.hiddenNorth
        hiddenSouth = place.hiddenSouth
    }

    private init(name: String, coordinate: CLLocationCoordinate2D?, stationID: String?) {
        id = UUID()
        self.name = name
        self.coordinate = coordinate
        self.stationID = stationID
        directions = [.north, .south]
        hiddenNorth = []
        hiddenSouth = []
    }

    func hidden(_ d: Direction) -> Set<String> { d == .north ? hiddenNorth : hiddenSouth }

    mutating func setHidden(_ routes: Set<String>, for d: Direction) {
        if d == .north { hiddenNorth = routes } else { hiddenSouth = routes }
    }

    func isChecked(_ route: String, _ d: Direction) -> Bool {
        directions.contains(d) && !hidden(d).contains(route)
    }

    /// A new place at `coordinate` (else the station, else no pin yet). Station defaults to the nearest one.
    /// A given station farther than Favorites first within from `coordinate` takes the pin (`PlacePin`).
    static func new(name: String, at coordinate: CLLocationCoordinate2D?, station: Station? = nil,
                    model: AppModel) -> PlaceDraft {
        var coord = coordinate ?? station.map(\.coordinate)
        if let station, let c = coord,
           PlacePin.movesToStation(pinLatitude: c.latitude, pinLongitude: c.longitude, station: station,
                                   radiusMeters: model.settings.favoritesRadiusMeters) {
            coord = station.coordinate
        }
        let pick = station ?? coord.flatMap {
            // Default pick follows "All": every system on in Settings → Systems.
            model.catalog.nearest(latitude: $0.latitude, longitude: $0.longitude,
                                  modes: model.settings.filterModes(nil), limit: 1).first?.station
        }
        return PlaceDraft(name: name, coordinate: coord, stationID: pick?.id)
    }
}

struct PlaceEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlaceDraft
    @State private var camera: MapCameraPosition
    @State private var search = AddressSearch()
    /// The tapped suggestion's lookup; a newer tap, typing or a drag cancels it so a late result can't win.
    @State private var lookup: Task<Void, Never>?
    @State private var stationQuery = ""

    init(draft: PlaceDraft) {
        _draft = State(initialValue: draft)
        // No pin yet: show all of NYC (camera only; nothing is saved until a station is picked).
        _camera = State(initialValue: .region(draft.coordinate.map(Self.region) ?? MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 40.73, longitude: -73.95),
            latitudinalMeters: 30_000, longitudinalMeters: 30_000)))
    }

    private static func region(_ center: CLLocationCoordinate2D) -> MKCoordinateRegion {
        MKCoordinateRegion(center: center, latitudinalMeters: 600, longitudinalMeters: 600)
    }

    private var station: Station? { draft.stationID.flatMap { model.catalog.station(id: $0) } }
    private var isNew: Bool { !model.places.contains { $0.id == draft.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Home, Work, Gym…", text: $draft.name)
                }
                Section {
                    TextField("Search address or place", text: $search.query)
                        .autocorrectionDisabled()
                    if !search.query.isEmpty {
                        ForEach(search.results, id: \.self) { result in
                            Button {
                                lookup?.cancel()
                                lookup = Task { await movePin(to: result) }
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(result.title).foregroundStyle(.primary)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        if search.noMatches {
                            Text("No matches").foregroundStyle(.secondary)
                        }
                    }
                    Map(position: $camera)
                        .frame(height: 200)
                        .overlay {
                            if draft.coordinate != nil {
                                Image(systemName: "mappin")
                                    .font(.title)
                                    .foregroundStyle(.red)
                                    .offset(y: -12)
                                    .allowsHitTesting(false)
                            }
                        }
                        .onMapCameraChange(frequency: .onEnd) {
                            lookup?.cancel()
                            if draft.coordinate != nil { draft.coordinate = $0.region.center }
                        }
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text("Location")
                } footer: {
                    Text(draft.coordinate == nil
                         ? "Search an address, or a station below. Then drag the map to put the pin on this place."
                         : "Search an address, or drag the map to put the pin on this place.")
                }
                stationSection
                if let station {
                    Section {
                        if station.directions.count > 1 {
                            Picker("Direction", selection: $draft.viewing) {
                                Text(station.northLabel).tag(Direction.north)
                                Text(station.southLabel).tag(Direction.south)
                            }
                            .pickerStyle(.segmented)
                        } else {
                            Text(label(station, draft.viewing))
                        }
                    } header: {
                        Text("Direction")
                    } footer: {
                        if station.directions.count == 1 {
                            Text("Trains only leave this station in one direction.")
                        }
                    }
                    Section {
                        ForEach(station.routes(toward: draft.viewing), id: \.self) { route in
                            Toggle(isOn: routeBinding(route, in: station)) {
                                HStack {
                                    if station.mode != .path {
                                        RouteBadge(route: route,
                                                   colorHex: RailLines.colorHex(mode: station.mode, code: route))
                                    } else {
                                        Text(route)
                                    }
                                }
                            }
                            .disabled(isLastChecked(route, in: station))
                        }
                    } header: {
                        Text("Routes")
                    } footer: {
                        Text(routesFooter(station))
                    }
                }
            }
            .onAppear(perform: keepDirectionValid)
            .onChange(of: search.query) { _, query in if !query.isEmpty { lookup?.cancel() } }
            .onChange(of: draft.stationID) { keepDirectionValid() }
            .navigationTitle(isNew ? "New Place" : "Edit Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || station == nil)
                }
            }
        }
    }

    private var stationSection: some View {
        Section("Station") {
            if let station {
                HStack {
                    Text(station.name).font(.headline)
                    Spacer()
                    Text(station.mode.displayName).font(.caption).foregroundStyle(.secondary)
                }
            }
            TextField("Search stations", text: $stationQuery)
                .autocorrectionDisabled()
            ForEach(stationChoices) { choice in
                Button {
                    draft.stationID = choice.id
                    draft.directions = [.north, .south]   // a new station starts with everything on
                    draft.hiddenNorth = []
                    draft.hiddenSouth = []
                    // A pin far from the chosen station (e.g. left at home) moves to it (`PlacePin`).
                    if draft.coordinate.map({
                        PlacePin.movesToStation(pinLatitude: $0.latitude, pinLongitude: $0.longitude,
                                                station: choice,
                                                radiusMeters: model.settings.favoritesRadiusMeters)
                    }) ?? true {
                        draft.coordinate = choice.coordinate
                        camera = .region(Self.region(choice.coordinate))
                    }
                    stationQuery = ""
                } label: {
                    HStack {
                        Text(choice.name).foregroundStyle(.primary)
                        Spacer()
                        if choice.id == draft.stationID { Image(systemName: "checkmark") }
                    }
                }
            }
        }
    }

    /// Search results, or the stations nearest the pin when the search is empty.
    private var stationChoices: [Station] {
        if stationQuery.isEmpty {
            guard let c = draft.coordinate else { return [] }
            return model.catalog.nearest(latitude: c.latitude, longitude: c.longitude,
                                         modes: model.settings.enabledModes, limit: 4).map(\.station)
        }
        return model.catalog.search(stationQuery, limit: 8, modes: model.settings.enabledModes)
    }

    /// Checked routes across both directions, as (direction, route).
    private func checkedRoutes(_ station: Station) -> [(Direction, String)] {
        station.directions.flatMap { d in
            station.routes(toward: d).filter { draft.isChecked($0, d) }.map { (d, $0) }
        }
    }

    private func isLastChecked(_ route: String, in station: Station) -> Bool {
        let checked = checkedRoutes(station)
        return checked.count == 1 && checked[0] == (draft.viewing, route)
    }

    private func label(_ station: Station, _ direction: Direction) -> String {
        direction == .north ? station.northLabel : station.southLabel
    }

    /// "Showing Uptown and Downtown." plus the last-route note when only one is checked.
    private func routesFooter(_ station: Station) -> String {
        let on = station.directions.filter { draft.directions.contains($0) }.map { label(station, $0) }
        let note = checkedRoutes(station).count == 1 ? " At least one route stays on." : ""
        return "Showing \(on.joined(separator: " and "))." + note
    }

    /// Applies the core rule (`SavedPlace.normalized`) so the editor shows what the board shows,
    /// then opens on the first direction that is on.
    private func keepDirectionValid() {
        guard let station else { return }
        let n = SavedPlace(id: draft.id, name: draft.name, latitude: 0, longitude: 0, stationID: station.id,
                           directions: draft.directions, hiddenNorth: draft.hiddenNorth,
                           hiddenSouth: draft.hiddenSouth).normalized(for: station)
        draft.directions = n.directions
        draft.hiddenNorth = n.hiddenNorth
        draft.hiddenSouth = n.hiddenSouth
        if !station.directions.contains(draft.viewing) || !draft.directions.contains(draft.viewing) {
            draft.viewing = station.directions.first(where: draft.directions.contains) ?? station.directions[0]
        }
    }

    /// Checking a route in a direction that is off turns it on with only that route; unchecking a
    /// direction's last route turns it off. The place's last checked route can't be unchecked.
    private func routeBinding(_ route: String, in station: Station) -> Binding<Bool> {
        Binding(
            get: { draft.isChecked(route, draft.viewing) },
            set: { on in
                let d = draft.viewing
                if on {
                    if draft.directions.contains(d) {
                        draft.setHidden(draft.hidden(d).subtracting([route]), for: d)
                    } else {
                        draft.directions.insert(d)
                        draft.setHidden(Set(station.routes(toward: d)).subtracting([route]), for: d)
                    }
                } else if !isLastChecked(route, in: station) {
                    draft.setHidden(draft.hidden(d).union([route]), for: d)
                    if station.routes(toward: d).allSatisfy({ !draft.isChecked($0, d) }) {
                        draft.directions.remove(d)
                    }
                }
            })
    }

    /// A tapped suggestion: the pin and map move there, and a station too far from it becomes the nearest one.
    private func movePin(to result: MKLocalSearchCompletion) async {
        guard let c = await search.coordinate(for: result), !Task.isCancelled else { return }
        draft.coordinate = c
        camera = .region(Self.region(c))
        search.query = ""
        let next = PlacePin.station(afterPinAt: c.latitude, c.longitude, current: station, catalog: model.catalog,
                                    modes: model.settings.filterModes(nil),
                                    radiusMeters: model.settings.favoritesRadiusMeters)
        if let next, next.id != draft.stationID {
            draft.stationID = next.id
            draft.directions = [.north, .south]   // a new station starts with everything on
            draft.hiddenNorth = []
            draft.hiddenSouth = []
        }
    }

    private func save() {
        guard let station, let coordinate = draft.coordinate else { return }
        model.upsert(SavedPlace(
            id: draft.id,
            name: draft.name.trimmingCharacters(in: .whitespaces),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            stationID: station.id,
            directions: draft.directions.intersection(station.directions),
            hiddenNorth: draft.hiddenNorth.intersection(station.routes),
            hiddenSouth: draft.hiddenSouth.intersection(station.routes)))
        dismiss()
    }
}

private extension Station {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
