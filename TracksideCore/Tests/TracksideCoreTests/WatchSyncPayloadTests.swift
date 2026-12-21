import Foundation
import Testing
@testable import TracksideCore

private func tempStore() -> SharedStore {
    SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
}

private func samplePayload(sentAt: Date = Date(timeIntervalSince1970: 1_797_890_400)) -> WatchSyncPayload {
    var settings = AppSettings()
    settings.enabledModes = [.subway]
    let places = [
        SavedPlace(name: "Home", latitude: 40.8, longitude: -73.95, stationID: "A15"),
        SavedPlace(name: "Work", latitude: 40.75, longitude: -73.98, stationID: "path-GRV",
                   directions: [.north], hiddenNorth: ["WTC"]),
    ]
    return WatchSyncPayload(places: places, settings: settings, sentAt: sentAt)
}

@Suite struct WatchSyncPayloadTests {
    @Test func roundTrip() throws {
        let p = samplePayload()
        #expect(WatchSyncPayload.decoded(from: try p.encoded()) == p)
    }

    @Test func emptyObjectDecodesToDefaults() throws {
        let p = try #require(WatchSyncPayload.decoded(from: Data("{}".utf8)))
        #expect(p.places == [])
        #expect(p.settings == AppSettings())
        #expect(p.sentAt == .distantPast)
    }

    @Test func unknownKeysIgnored() throws {
        let json = #"{"places":[],"futureField":1,"sentAt":"2026-12-20T22:00:00Z"}"#
        let p = try #require(WatchSyncPayload.decoded(from: Data(json.utf8)))
        #expect(p.places == [])
        #expect(p.sentAt == ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
    }

    @Test func garbageIsNil() {
        #expect(WatchSyncPayload.decoded(from: Data("nope".utf8)) == nil)
    }

    @Test func v1SamplePinned() throws {
        let json = #"""
        {"places":[{"id":"11111111-1111-1111-1111-111111111111","name":"Home","latitude":40.8,"longitude":-73.95,"radiusMeters":241.4,"stationID":"A15","directions":["N","S"],"hiddenNorth":[],"hiddenSouth":[]}],"settings":{},"sentAt":"2026-12-20T22:00:00Z"}
        """#
        let p = try #require(WatchSyncPayload.decoded(from: Data(json.utf8)))
        #expect(p.places.map(\.name) == ["Home"])
        #expect(p.places.map(\.stationID) == ["A15"])
        #expect(p.settings == AppSettings())
        #expect(p.sentAt == ISO8601DateFormatter().date(from: "2026-12-20T22:00:00Z"))
    }

    @Test func applyWritesPlacesAndSettings() {
        let store = tempStore()
        let p = samplePayload()
        #expect(store.applySync(p))
        #expect(store.savedPlaces == p.places)
        #expect(store.settings == p.settings)
    }

    @Test func olderPayloadIgnored() {
        let store = tempStore()
        let t = Date(timeIntervalSince1970: 1_797_890_400)
        let newer = samplePayload(sentAt: t)
        #expect(store.applySync(newer))

        let older = WatchSyncPayload(places: [], settings: AppSettings(), sentAt: t.addingTimeInterval(-60))
        #expect(!store.applySync(older))
        #expect(store.savedPlaces == newer.places)
        #expect(store.settings == newer.settings)

        let sameTime = WatchSyncPayload(places: [], settings: AppSettings(), sentAt: t)
        #expect(!store.applySync(sameTime))
        #expect(store.savedPlaces == newer.places)
        #expect(store.settings == newer.settings)
    }

    @Test func subSecondSurvivesRoundTrip() throws {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let sentAt = try #require(f.date(from: "2026-12-20T22:00:00.250Z"))
        let p = samplePayload(sentAt: sentAt)
        let back = try #require(WatchSyncPayload.decoded(from: try p.encoded()))
        #expect(abs(back.sentAt.timeIntervalSince(sentAt)) < 0.001)
    }

    @Test func subSecondNewerIsApplied() throws {
        let store = tempStore()
        let t = Date(timeIntervalSince1970: 1_797_890_400)
        let first = try #require(WatchSyncPayload.decoded(from: try samplePayload(sentAt: t).encoded()))
        #expect(store.applySync(first))

        let later = WatchSyncPayload(places: [], settings: AppSettings(), sentAt: t.addingTimeInterval(0.3))
        let second = try #require(WatchSyncPayload.decoded(from: try later.encoded()))
        #expect(store.applySync(second))
        #expect(store.savedPlaces == [])
    }

    private static let malformedPlacesJSON = #"""
    {"places":[{"id":"11111111-1111-1111-1111-111111111111","name":"Home","latitude":40.8,"longitude":-73.95,"radiusMeters":241.4,"stationID":"A15","directions":["N","S"],"hiddenNorth":[],"hiddenSouth":[]},{"id":"22222222-2222-2222-2222-222222222222","name":"Work","latitude":40.75,"longitude":-73.98,"radiusMeters":241.4,"directions":["N"],"hiddenNorth":[],"hiddenSouth":[]}],"settings":{},"sentAt":"SENT_AT"}
    """#

    @Test func unreadablePlaceRejectsPayload() {
        let json = Self.malformedPlacesJSON.replacingOccurrences(of: "SENT_AT", with: "2026-12-20T22:00:00Z")
        #expect(WatchSyncPayload.decoded(from: Data(json.utf8)) == nil)
    }

    @Test func unreadablePlaceKeepsStoredPlaces() throws {
        let store = tempStore()
        let t = Date(timeIntervalSince1970: 1_797_890_400)
        let original = WatchSyncPayload(
            places: [SavedPlace(name: "Home", latitude: 40.8, longitude: -73.95, stationID: "A15")],
            settings: AppSettings(), sentAt: t)
        #expect(store.applySync(original))

        let later = ISO8601DateFormatter().string(from: t.addingTimeInterval(60))
        let json = Self.malformedPlacesJSON.replacingOccurrences(of: "SENT_AT", with: later)
        // Simulate the receiver: only apply a payload that decoded.
        if let incoming = WatchSyncPayload.decoded(from: Data(json.utf8)) {
            _ = store.applySync(incoming)
        }
        #expect(store.savedPlaces == original.places)
    }
}
