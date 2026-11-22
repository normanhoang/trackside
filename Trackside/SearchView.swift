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
                    row(station)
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

    /// Like the card header, the name has priority: badges (or the system's name) sit beside it
    /// only when everything fits on one line, else they wrap under it.
    private func row(_ station: Station) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                Text(station.name).fixedSize()
                Spacer(minLength: 8)
                trailing(station).fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(station.name).fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 4) { trailing(station) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func trailing(_ station: Station) -> some View {
        if station.mode == .subway {
            GroupedBadges(routes: station.routes, mode: station.mode)
        } else {
            Text(station.mode.displayName).font(.caption.weight(.bold)).foregroundStyle(.secondary)
        }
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
