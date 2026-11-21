import SwiftUI
import CoreLocation
import TransitCore

struct NearbyView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @State private var modeFilter: Mode? = nil
    @State private var draft: PlaceDraft?
    @State private var favorite: ResolvedBoard?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("Mode", selection: $modeFilter) {
                    Text("All").tag(Mode?.none)
                    Text("Subway").tag(Mode?.some(.subway))
                    Text("PATH").tag(Mode?.some(.path))
                }
                .pickerStyle(.segmented)

                if location.isDenied {
                    LocationOffBanner()
                } else if location.failed {
                    LocationFailedBanner { location.refresh() }
                } else if location.location == nil {
                    ProgressView("Finding your location…").padding(.top, 40)
                }

                if let favorite {
                    StationCardView(station: favorite.station, direction: favorite.direction,
                                    allowedRoutes: favorite.allowedRoutes, place: favorite.place)
                }
                ForEach(nearby, id: \.station.id) { item in
                    StationCardView(station: item.station, meters: item.meters) {
                        draft = PlaceDraft.new(name: "", at: location.location?.coordinate,
                                               station: item.station, model: model)
                    }
                }
            }
            .padding(.horizontal)
        }
        .navigationTitle("Nearby")
        .refreshable { await reload(forceLocation: true) }
        .task(id: TaskKey(loc: location.location?.coordinate, mode: modeFilter,
                          places: model.places, radius: model.settings.favoritesRadiusMeters,
                          activation: model.activations)) { await reload() }
        .sheet(item: $draft) { PlaceEditorView(draft: $0) }
    }

    /// "Favorites first within": a saved place containing the current location goes on top.
    private func resolveFavorite() -> ResolvedBoard? {
        guard let loc = codableLocation,
              case .board(let b) = SourceResolver.resolve(.auto(mode: modeFilter), location: loc,
                                                          store: model.store, catalog: model.catalog,
                                                          settings: model.settings),
              b.place != nil
        else { return nil }
        return b
    }

    private var nearby: [(station: Station, meters: Double)] {
        guard let c = location.location?.coordinate else { return [] }
        return model.catalog.nearest(latitude: c.latitude, longitude: c.longitude, mode: modeFilter, limit: 8)
    }

    private var codableLocation: CodableLocation? {
        location.location.map {
            CodableLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude, at: $0.timestamp)
        }
    }

    private func reload(forceLocation: Bool = false) async {
        if forceLocation { location.refresh() }
        favorite = resolveFavorite()
        var stations = nearby.map(\.station)
        if let favorite { stations.append(favorite.station) }
        await model.refresh(stations)
        if let loc = location.location {
            for station in nearby.map(\.station) { await model.walkingETA(to: station, from: loc) }
        }
    }

    private struct TaskKey: Equatable {
        let lat: Double?, lon: Double?, mode: Mode?, places: [SavedPlace], radius: Double, activation: Int
        init(loc: CLLocationCoordinate2D?, mode: Mode?, places: [SavedPlace], radius: Double, activation: Int) {
            lat = loc?.latitude; lon = loc?.longitude; self.mode = mode
            self.places = places; self.radius = radius; self.activation = activation
        }
    }
}

struct LocationOffBanner: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Location is off", systemImage: "location.slash").font(.subheadline.weight(.semibold))
            Text("Search for a station, or allow location to see what's nearby.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.footnote)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Shown when the fix request fails or no fix arrives within 10 s, so Nearby never spins forever.
struct LocationFailedBanner: View {
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Can't get your location", systemImage: "location.slash").font(.subheadline.weight(.semibold))
            Text("Try again, or search for a station by name.")
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button("Retry", action: retry)
                NavigationLink("Search stations") { SearchView() }
            }
            .font(.footnote)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }
}
