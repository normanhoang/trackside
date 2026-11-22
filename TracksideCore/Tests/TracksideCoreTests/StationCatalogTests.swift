import Foundation
import Testing
@testable import TracksideCore

@Suite struct StationCatalogTests {
    let catalog = StationCatalog.bundled

    @Test func timesSqComplexStops() throws {
        let s = try #require(catalog.station(id: "complex-611"))
        #expect(s.name == "Times Sq-42 St")
        #expect(Set(s.stopIDs) == ["127", "725", "R16", "902", "A27"])
        #expect(s.stopLabels["725"] == ["Queens", "Hudson Yards"])
        #expect(Set(s.routes).isSuperset(of: ["GS", "A", "C", "E"]))
    }

    @Test func oneTenthStreetTwoThree() throws {
        let s = try #require(catalog.stations.first { $0.stopIDs.contains("227") })
        #expect(s.routes == ["2", "3"])
    }

    @Test func nearestSubwayNear110th() throws {
        let hit = try #require(catalog.nearest(latitude: 40.7995, longitude: -73.9516, mode: .subway, limit: 1).first)
        #expect(hit.station.stopIDs.contains("227"))
        #expect(hit.meters < 300)
    }

    @Test func nearestPathNearChristopher() throws {
        let hit = try #require(catalog.nearest(latitude: 40.7331, longitude: -74.0071, mode: .path, limit: 1).first)
        #expect(hit.station.id == "path-CHR")
    }

    @Test func nearestIsSortedAndRespectsLimitAndMode() {
        let hits = catalog.nearest(latitude: 40.7331, longitude: -74.0071, mode: nil, limit: 5)
        #expect(hits.count == 5)
        #expect(hits.map(\.meters) == hits.map(\.meters).sorted())
        let path = catalog.nearest(latitude: 40.7331, longitude: -74.0071, mode: .path, limit: 50)
        #expect(path.count == 13)
        #expect(path.allSatisfy { $0.station.mode == .path })
    }

    @Test func searchFindsSubwayAndPathChristopher() {
        let ids = catalog.search("christopher", limit: 10).map(\.id)
        #expect(ids.contains("path-CHR"))
        #expect(catalog.search("christopher", limit: 10).contains { $0.mode == .subway && $0.name == "Christopher St-Stonewall" })
    }

    @Test func searchIsCaseAndDiacriticInsensitiveAndPrefixFirst() {
        let a = StationCatalog(stations: [
            Station(id: "x1", name: "Grand Central", mode: .subway, stopIDs: ["1"], routes: [], latitude: 0, longitude: 0, northLabel: "", southLabel: ""),
            Station(id: "x2", name: "Central Park Nord", mode: .subway, stopIDs: ["2"], routes: [], latitude: 0, longitude: 0, northLabel: "", southLabel: ""),
            Station(id: "x3", name: "Café Éclair", mode: .subway, stopIDs: ["3"], routes: [], latitude: 0, longitude: 0, northLabel: "", southLabel: ""),
        ])
        #expect(a.search("CENTRAL", limit: 5).map(\.id) == ["x2", "x1"])
        #expect(a.search("cafe e", limit: 5).map(\.id) == ["x3"])
        #expect(a.search("  ", limit: 5).isEmpty)
    }

    @Test func pathCodesAreTheThirteenRidePathCodes() {
        let codes = Set(catalog.stations.filter { $0.mode == .path }.flatMap(\.stopIDs))
        #expect(codes == ["NWK", "HAR", "JSQ", "GRV", "NEW", "EXP", "HOB", "WTC", "CHR", "09S", "14S", "23S", "33S"])
    }

    @Test func pathRoutesCoverAllReachableTerminals() throws {
        let jsq = try #require(catalog.station(id: "path-JSQ"))
        #expect(Set(jsq.routes).isSuperset(of: ["33S", "HOB", "NWK", "WTC"]))
        let new = try #require(catalog.station(id: "path-NEW"))
        #expect(Set(new.routes).isSuperset(of: ["33S", "HOB", "JSQ", "WTC"]))
    }

    // MARK: Modes sets (R2)

    @Test func nearestWithModesSet() throws {
        let subway = try #require(catalog.nearest(latitude: 40.75058844, longitude: -73.99358408,
                                                  modes: [.subway], limit: 1).first)
        #expect(subway.station.mode == .subway)
        let rail = try #require(catalog.nearest(latitude: 40.75058844, longitude: -73.99358408,
                                                modes: [.lirr], limit: 1).first)
        #expect(rail.station.id == "lirr-237")
    }

    @Test func searchWithModesSet() {
        let city = catalog.search("Penn", limit: 50, modes: [.subway, .path])
        #expect(!city.contains { $0.mode.isRail })
        let all = catalog.search("Penn", limit: 50, modes: Set(Mode.allCases))
        #expect(all.contains { $0.id == "lirr-237" })
    }
}
