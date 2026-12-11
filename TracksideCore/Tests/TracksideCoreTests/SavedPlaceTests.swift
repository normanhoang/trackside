import Foundation
import Testing
@testable import TracksideCore

@Suite struct SavedPlaceTests {
    @Test func legacyPlaceDecodesAsOneDirection() throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"Home","latitude":40.8,"longitude":-73.95,"radiusMeters":241.4,"stationID":"complex-441","direction":"S","hiddenRoutes":["3"]}"#
        let p = try JSONDecoder().decode(SavedPlace.self, from: Data(json.utf8))
        #expect(p.directions == [.south])
        #expect(p.hidden(.south) == ["3"])
        #expect(p.hidden(.north).isEmpty)
    }

    @Test func newPlaceDefaultsToBothDirectionsAllRoutes() {
        let p = SavedPlace(name: "Work", latitude: 0, longitude: 0, stationID: "complex-611")
        #expect(p.directions == [.north, .south])
        #expect(p.hiddenNorth.isEmpty && p.hiddenSouth.isEmpty)
    }

    @Test func encodesOnlyNewKeysAndRoundTrips() throws {
        let p = SavedPlace(name: "Work", latitude: 1, longitude: 2, stationID: "path-GRV",
                           directions: [.north, .south], hiddenNorth: ["WTC"], hiddenSouth: ["HOB"])
        let data = try JSONEncoder().encode(p)
        let keys = Set(try #require(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys)
        #expect(keys == ["id", "name", "latitude", "longitude", "radiusMeters", "stationID",
                         "directions", "hiddenNorth", "hiddenSouth"])
        #expect(try JSONDecoder().decode(SavedPlace.self, from: data) == p)
    }

    @Test func emptyDirectionsDecodeAsBoth() throws {
        let json = #"{"id":"11111111-1111-1111-1111-111111111111","name":"X","latitude":0,"longitude":0,"radiusMeters":241.4,"stationID":"complex-441","directions":[],"hiddenNorth":[],"hiddenSouth":[]}"#
        #expect(try JSONDecoder().decode(SavedPlace.self, from: Data(json.utf8)).directions == [.north, .south])
    }

    @Test func setHiddenWritesOneDirection() {
        var p = SavedPlace(name: "W", latitude: 0, longitude: 0, stationID: "complex-441")
        p.setHidden(["2"], for: .north)
        #expect(p.hiddenNorth == ["2"] && p.hiddenSouth.isEmpty)
    }
}

/// One rule for "which directions are on" shared by the board and the editor.
@Suite struct SavedPlaceNormalizedTests {
    private func station(_ id: String) throws -> Station { try #require(StationCatalog.bundled.station(id: id)) }

    @Test func oldLastStopPlaceKeepsItsHiddenRoutes() throws {
        // Saved as Downtown at Flatbush Av (no departures that way) with the 5 hidden.
        let p = SavedPlace(name: "F", latitude: 0, longitude: 0, stationID: "complex-359", direction: .south, hiddenRoutes: ["5"])
        let n = p.normalized(for: try station("complex-359"))
        #expect(n.directions == [.north])
        #expect(n.hidden(.north) == ["5"])
    }

    @Test func directionWithNothingCheckedIsTurnedOff() throws {
        let p = SavedPlace(name: "X", latitude: 0, longitude: 0, stationID: "complex-441",
                           hiddenNorth: ["2", "3"], hiddenSouth: ["3"])
        let n = p.normalized(for: try station("complex-441"))
        #expect(n.directions == [.south])
        #expect(n.hidden(.south) == ["3"])
    }

    @Test func nothingCheckedAnywhereRestoresListedRoutes() throws {
        let p = SavedPlace(name: "X", latitude: 0, longitude: 0, stationID: "complex-441", direction: .south,
                           hiddenRoutes: ["2", "3"])
        let n = p.normalized(for: try station("complex-441"))
        #expect(n.directions == [.south])
        #expect(n.hidden(.south).isEmpty)
    }
}

/// A place's pin starts at the phone's position; choosing a far station must move it there.
@Suite struct PlacePinTests {
    private let newport = StationCatalog.bundled.station(id: "path-NEW")!   // 40.727, -74.0338

    @Test func pinAtHomeMovesToFarStation() {
        // Pin left at home (110 St, Manhattan): miles from Newport.
        #expect(PlacePin.movesToStation(pinLatitude: 40.7995, pinLongitude: -73.9520,
                                        station: newport, radiusMeters: 243.84))
    }

    @Test func pinNearStationStays() {
        // An office pin ~150 m from Newport: inside 800 ft, so the user's pin stays.
        #expect(!PlacePin.movesToStation(pinLatitude: 40.7283, pinLongitude: -74.0338,
                                         station: newport, radiusMeters: 243.84))
    }

    @Test func pinJustPastRadiusMoves() {
        // ~300 m from Newport: past 800 ft, so the widget would never use it there.
        #expect(PlacePin.movesToStation(pinLatitude: 40.7297, pinLongitude: -74.0338,
                                        station: newport, radiusMeters: 243.84))
    }

    @Test func widerRadiusKeepsFartherPin() {
        // The same ~300 m pin is fine when Favorites first within is 1 mi.
        #expect(!PlacePin.movesToStation(pinLatitude: 40.7297, pinLongitude: -74.0338,
                                         station: newport, radiusMeters: 1609.34))
    }

    // Station after the pin moves (address search): pin ~150 m from Newport.
    @Test func keepsStationNearPin() {
        let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                                 modes: Set(Mode.allCases), radiusMeters: 243.84)
        #expect(s?.id == "path-NEW")
    }

    @Test func farStationSwitchesToNearest() {
        let home = StationCatalog.bundled.station(id: "complex-441")!
        let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: home, catalog: .bundled,
                                 modes: Set(Mode.allCases), radiusMeters: 243.84)
        #expect(s?.id == "path-NEW")
    }

    @Test func noStationPicksNearest() {
        let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: nil, catalog: .bundled,
                                 modes: Set(Mode.allCases), radiusMeters: 243.84)
        #expect(s?.id == "path-NEW")
    }

    @Test func respectsModes() {
        let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                                 modes: [.subway], radiusMeters: 243.84)
        #expect(s?.mode == .subway)
    }

    @Test func noModesKeepsCurrent() {
        let s = PlacePin.station(afterPinAt: 40.7283, -74.0338, current: newport, catalog: .bundled,
                                 modes: [], radiusMeters: 1)
        #expect(s?.id == "path-NEW")
    }
}
