import MapKit
import Observation

/// The place editor's address search: Apple's suggestions as you type, then the tapped one's spot.
@MainActor @Observable
final class AddressSearch: NSObject, MKLocalSearchCompleterDelegate {
    /// Setting this asks for suggestions; empty clears them.
    var query = "" {
        didSet {
            if query.isEmpty {
                completer.cancel()
                results = []
                noMatches = false
            } else {
                completer.queryFragment = query
            }
        }
    }
    private(set) var results: [MKLocalSearchCompletion] = []
    /// No suggestions came back, or the tapped one has no spot (e.g. offline).
    private(set) var noMatches = false

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.resultTypes = [.address, .pointOfInterest]
        // Biased to NYC (the editor's default center).
        completer.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 40.73, longitude: -73.95),
                                              latitudinalMeters: 60_000, longitudinalMeters: 60_000)
        completer.delegate = self
    }

    /// The suggestion's spot, or nil (and "No matches") when the lookup fails or finds nothing.
    func coordinate(for completion: MKLocalSearchCompletion) async -> CLLocationCoordinate2D? {
        let item = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: completion)).start()
            .mapItems.first
        guard let item else {
            noMatches = true
            return nil
        }
        return item.location.coordinate
    }

    // The completer calls back for its latest query fragment only, so older results never land late.
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = Array(completer.results.prefix(5))
        MainActor.assumeIsolated {
            guard !query.isEmpty else { return }
            results = found
            noMatches = found.isEmpty
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated {
            guard !query.isEmpty else { return }
            results = []
            noMatches = true
        }
    }
}
