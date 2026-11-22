import Foundation

public struct StationCatalog: Sendable {
    public let stations: [Station]
    private let byID: [String: Station]
    private let searchKeys: [String]   // folded names, parallel to `stations`

    public init(stations: [Station]) {
        self.stations = stations
        self.byID = Dictionary(stations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.searchKeys = stations.map { Self.fold($0.name) }
    }

    /// Subway (generated), PATH (hand-written), LIRR and Metro-North (generated) stations
    /// from the package resources.
    public static let bundled: StationCatalog = {
        func load(_ name: String) -> [Station] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let stations = try? JSONDecoder().decode([Station].self, from: data)
            else { fatalError("Missing or invalid bundled resource \(name).json") }
            return stations
        }
        return StationCatalog(stations: load("subway_stations") + load("path_stations")
                              + load("lirr_stations") + load("mnr_stations"))
    }()

    public func station(id: String) -> Station? { byID[id] }

    public func nearest(latitude: Double, longitude: Double, mode: Mode?, limit: Int)
        -> [(station: Station, meters: Double)] {
        nearest(latitude: latitude, longitude: longitude, modes: mode.map { [$0] } ?? Set(Mode.allCases),
                limit: limit)
    }

    public func nearest(latitude: Double, longitude: Double, modes: Set<Mode>, limit: Int)
        -> [(station: Station, meters: Double)] {
        guard limit > 0 else { return [] }
        let ranked = stations
            .filter { modes.contains($0.mode) }
            .map { (station: $0, meters: Self.haversine(latitude, longitude, $0.latitude, $0.longitude)) }
            .sorted { $0.meters < $1.meters }
        return Array(ranked.prefix(limit))
    }

    /// Case- and diacritic-insensitive substring match on the name; prefix matches rank first.
    public func search(_ query: String, limit: Int) -> [Station] {
        search(query, limit: limit, modes: Set(Mode.allCases))
    }

    public func search(_ query: String, limit: Int, modes: Set<Mode>) -> [Station] {
        let q = Self.fold(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !q.isEmpty, limit > 0 else { return [] }
        var prefix: [Station] = []
        var contains: [Station] = []
        for (station, key) in zip(stations, searchKeys) where modes.contains(station.mode) {
            if key.hasPrefix(q) { prefix.append(station) }
            else if key.contains(q) { contains.append(station) }
        }
        return Array((prefix + contains).prefix(limit))
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func haversine(_ lat1: Double, _ lon1: Double, _ lat2: Double, _ lon2: Double) -> Double {
        let r = 6_371_000.0
        let p1 = lat1 * .pi / 180, p2 = lat2 * .pi / 180
        let dp = (lat2 - lat1) * .pi / 180, dl = (lon2 - lon1) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }
}
