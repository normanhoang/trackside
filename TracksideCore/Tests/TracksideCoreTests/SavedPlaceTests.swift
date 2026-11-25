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
