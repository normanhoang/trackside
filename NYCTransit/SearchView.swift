import SwiftUI
import CoreLocation
import TransitCore

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @State private var query = ""

    var body: some View {
        List {
            if location.isDenied {
                LocationOffBanner().listRowSeparator(.hidden)
            }
            ForEach(model.catalog.search(query, limit: 30)) { station in
                NavigationLink(value: station) {
                    HStack {
                        Text(station.name)
                        Spacer()
                        if station.mode == .path {
                            Text("PATH").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        } else {
                            ForEach(station.routes, id: \.self) { RouteBadge(route: $0, colorHex: nil, size: 18) }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if query.isEmpty && !location.isDenied {
                ContentUnavailableView("Search stations", systemImage: "magnifyingglass",
                                       description: Text("Subway and PATH stations by name."))
            }
        }
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Station name")
        .navigationDestination(for: Station.self) { StationDetailView(station: $0) }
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
