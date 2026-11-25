import Foundation
import Testing
@testable import TracksideCore

/// Which routes leave a station in each direction: none toward a line's end at its terminal.
@Suite struct StationDirectionTests {
    private let catalog = StationCatalog.bundled

    private func station(_ id: String) throws -> Station {
        try #require(catalog.station(id: id))
    }

    // MARK: PATH: 33S and WTC trains go to NY; HOB, JSQ and NWK trains go to NJ.

    @Test func pathMidLineSplitsRoutesByDestination() throws {
        let chr = try station("path-CHR")
        #expect(chr.routes(toward: .north) == ["33S"])
        #expect(chr.routes(toward: .south) == ["HOB", "JSQ"])
        #expect(chr.directions == [.north, .south])
        let new = try station("path-NEW")
        #expect(new.routes(toward: .north) == ["33S", "WTC"])
        #expect(new.routes(toward: .south) == ["HOB", "JSQ"])
    }

    @Test func pathTerminalsHaveOneDirection() throws {
        #expect(try station("path-NWK").directions == [.north])
        // Hoboken isn't a one-way terminal: late-night JSQ-33S trains via Hoboken leave it toward JSQ.
        #expect(try station("path-HOB").routes(toward: .south) == ["JSQ"])
        #expect(try station("path-WTC").directions == [.south])
        #expect(try station("path-33S").directions == [.south])
    }

    // MARK: Subway

    @Test func subwayTerminalsHaveOneDirection() throws {
        let flatbush = try station("complex-359")
        #expect(flatbush.directions == [.north])
        #expect(flatbush.routes(toward: .north) == ["2", "5"])
        #expect(flatbush.routes(toward: .south).isEmpty)
        #expect(try station("complex-293").directions == [.south])   // Van Cortlandt Park
    }

    @Test func subwayComplexDropsOnlyTheTerminatingLine() throws {
        // Times Sq: the shuttle platform only departs toward Grand Central (south); the rest run both ways.
        let timesSq = try station("complex-611")
        #expect(!timesSq.routes(toward: .north).contains("GS"))
        #expect(timesSq.routes(toward: .south).contains("GS"))
        #expect(timesSq.routes(toward: .north).contains("1"))
        // Chambers St: the E ends at World Trade Center (E01), so no E departs downtown.
        let chambers = try station("complex-624")
        #expect(chambers.routes(toward: .north).contains("E"))
        #expect(!chambers.routes(toward: .south).contains("E"))
    }

    @Test func subwayMidLineKeepsEveryRoute() throws {
        let s = try station("complex-441")   // 110 St-Malcolm X Plaza
        #expect(s.routes(toward: .north) == ["2", "3"])
        #expect(s.routes(toward: .south) == ["2", "3"])
    }

    // MARK: Railroads

    @Test func cityTerminalsOnlyLeaveTheCity() throws {
        #expect(try station("lirr-237").directions == [.south])   // Penn Station
        #expect(try station("mnr-1").directions == [.south])      // Grand Central
        #expect(try station("mnr-172").directions == [.north])    // Waterbury: its shuttle ends at Bridgeport
        #expect(try station("mnr-51").directions == [.north])     // Poughkeepsie
        let jamaica = try station("lirr-102")
        #expect(jamaica.directions == [.north, .south])
    }

    // MARK: Data without direction lists

    @Test func missingDirectionListsMeanEveryRoute() {
        let s = Station(id: "x", name: "X", mode: .subway, stopIDs: ["X1"], routes: ["1", "2"],
                        latitude: 0, longitude: 0, northLabel: "Uptown", southLabel: "Downtown")
        #expect(s.routes(toward: .north) == ["1", "2"])
        #expect(s.routes(toward: .south) == ["1", "2"])
        #expect(s.directions == [.north, .south])
    }
}
