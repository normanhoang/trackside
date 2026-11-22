import SwiftUI
import CoreLocation
import TracksideCore

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @State private var query = ""
    @State private var modeFilter: Mode? = nil

    var body: some View {
        List {
            ModeFilterControl(selection: $modeFilter).listRowSeparator(.hidden)
            if location.isDenied {
                LocationOffBanner().listRowSeparator(.hidden)
            }
            ForEach(model.catalog.search(query, limit: 30, modes: model.settings.filterModes(modeFilter))) { station in
                NavigationLink(value: station) {
                    HStack {
                        Text(station.name)
                        Spacer()
                        if station.mode == .subway {
                            ForEach(station.routes, id: \.self) { RouteBadge(route: $0, colorHex: nil, size: 18) }
                        } else {
                            Text(station.mode.displayName).font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if query.isEmpty && !location.isDenied {
                let rail = !model.settings.filterModes(modeFilter).isDisjoint(with: [.lirr, .mnr])
                ContentUnavailableView("Search stations", systemImage: "magnifyingglass",
                                       description: Text(rail ? "Subway, PATH and railroad stations by name."
                                                              : "Subway and PATH stations by name."))
            }
        }
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Station name")
        .navigationDestination(for: Station.self) { StationDetailView(station: $0) }
        .resetsFilter($modeFilter)
    }
}

struct StationDetailView: View {
    let station: Station
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @State private var draft: PlaceDraft?

    var body: some View {
        ScrollView {
            StationCardView(station: station, meters: meters) {
                draft = PlaceDraft.new(name: "", at: location.location?.coordinate, station: station, model: model)
            }
            .padding()
        }
        .navigationTitle(station.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: model.activations) { await model.refresh([station]) }
        .refreshable { await model.refresh([station]) }
        .sheet(item: $draft) { PlaceEditorView(draft: $0) }
    }

    private var meters: Double? {
        location.location.map {
            $0.distance(from: CLLocation(latitude: station.latitude, longitude: station.longitude))
        }
    }
}
