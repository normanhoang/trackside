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
    var direction: Direction
    var hiddenRoutes: Set<String>

    init(_ place: SavedPlace) {
        id = place.id
        name = place.name
        coordinate = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
        stationID = place.stationID
        direction = place.direction
        hiddenRoutes = place.hiddenRoutes
    }

    private init(name: String, coordinate: CLLocationCoordinate2D?, stationID: String?) {
        id = UUID()
        self.name = name
        self.coordinate = coordinate
        self.stationID = stationID
        direction = .south
        hiddenRoutes = []
    }

    /// A new place at `coordinate` (else the station, else no pin yet). Station defaults to the nearest one.
    static func new(name: String, at coordinate: CLLocationCoordinate2D?, station: Station? = nil,
                    model: AppModel) -> PlaceDraft {
        let coord = coordinate ?? station.map(\.coordinate)
        let pick = station ?? coord.flatMap {
            // Default pick follows "All" (the effective Auto set), so railroads appear only when asked.
            model.catalog.nearest(latitude: $0.latitude, longitude: $0.longitude,
                                  modes: model.settings.effectiveAutoModes, limit: 1).first?.station
        }
        return PlaceDraft(name: name, coordinate: coord, stationID: pick?.id)
    }
}

struct PlaceEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PlaceDraft
    @State private var camera: MapCameraPosition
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
                            if draft.coordinate != nil { draft.coordinate = $0.region.center }
                        }
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text("Location")
                } footer: {
                    Text(draft.coordinate == nil
                         ? "Search for a station below, then drag the map to put the pin on this place."
                         : "Drag the map to put the pin on this place.")
                }
                stationSection
                if let station {
                    Section {
                        if station.directions.count > 1 {
                            Picker("Direction", selection: $draft.direction) {
                                Text(station.northLabel).tag(Direction.north)
                                Text(station.southLabel).tag(Direction.south)
                            }
                            .pickerStyle(.segmented)
                        } else {
                            Text(label(station, draft.direction))
                        }
                    } header: {
                        Text("Direction")
                    } footer: {
                        if station.directions.count == 1 {
                            Text("Trains only leave this station in one direction.")
                        }
                    }
                    Section {
                        ForEach(station.routes(toward: draft.direction), id: \.self) { route in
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
                        Text("At least one route stays on.")
                    }
                }
            }
            .onAppear(perform: keepDirectionValid)
            .onChange(of: draft.stationID) { keepDirectionValid() }
            .onChange(of: draft.direction) { keepDirectionValid() }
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
                    draft.hiddenRoutes = []
                    if draft.coordinate == nil {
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

    private func checkedRoutes(_ station: Station) -> [String] {
        station.routes(toward: draft.direction).filter { !draft.hiddenRoutes.contains($0) }
    }

    private func label(_ station: Station, _ direction: Direction) -> String {
        direction == .north ? station.northLabel : station.southLabel
    }

    /// Only directions with departures can be picked, and one of their routes stays on.
    private func keepDirectionValid() {
        guard let station else { return }
        if !station.directions.contains(draft.direction) { draft.direction = station.directions[0] }
        let departing = station.routes(toward: draft.direction)
        if departing.allSatisfy(draft.hiddenRoutes.contains) { draft.hiddenRoutes.subtract(departing) }
    }

    private func isLastChecked(_ route: String, in station: Station) -> Bool {
        checkedRoutes(station) == [route]
    }

    private func routeBinding(_ route: String, in station: Station) -> Binding<Bool> {
        Binding(
            get: { !draft.hiddenRoutes.contains(route) },
            set: { on in
                if on { draft.hiddenRoutes.remove(route) }
                else if !isLastChecked(route, in: station) { draft.hiddenRoutes.insert(route) }
            })
    }

    private func save() {
        guard let station, let coordinate = draft.coordinate else { return }
        model.upsert(SavedPlace(
            id: draft.id,
            name: draft.name.trimmingCharacters(in: .whitespaces),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            stationID: station.id,
            direction: draft.direction,
            hiddenRoutes: draft.hiddenRoutes.intersection(station.routes)))
        dismiss()
    }
}

private extension Station {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}
