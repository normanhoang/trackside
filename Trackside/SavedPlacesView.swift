import SwiftUI
import TracksideCore

struct SavedPlacesView: View {
    @Environment(AppModel.self) private var model
    @Environment(LocationService.self) private var location
    @State private var draft: PlaceDraft?

    var body: some View {
        List {
            ForEach(model.places) { place in
                Group {
                    if let board = model.board(for: place) {
                        StationCardView(station: board.station, direction: board.direction,
                                        allowedRoutes: board.allowedRoutes,
                                        routesByDirection: board.routesByDirection, place: place)
                    } else {
                        Text("\(place.name): station not found").foregroundStyle(.secondary)
                    }
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .swipeActions(edge: .leading) {
                    Button("Edit") { draft = PlaceDraft(place) }.tint(.blue)
                }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { draft = PlaceDraft(place) }
                }
            }
            .onMove { from, to in
                var list = model.places
                list.move(fromOffsets: from, toOffset: to)
                model.setPlaces(list)
            }
            .onDelete { offsets in
                var list = model.places
                list.remove(atOffsets: offsets)
                model.setPlaces(list)
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.places.isEmpty {
                ContentUnavailableView("No saved places", systemImage: "heart",
                                       description: Text("Add home, work or anywhere you catch a train."))
            }
        }
        .navigationTitle("Saved")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    draft = PlaceDraft.new(name: "", at: location.location?.coordinate, model: model)
                } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add place")
            }
        }
        .task(id: TaskKey(places: model.places, activation: model.activations)) { await refresh() }
        .refreshable { await refresh() }
        .sheet(item: $draft) { PlaceEditorView(draft: $0) }
    }

    private func refresh() async {
        await model.refresh(model.places.compactMap { model.catalog.station(id: $0.stationID) })
    }

    private struct TaskKey: Equatable {
        let places: [SavedPlace], activation: Int
    }
}
