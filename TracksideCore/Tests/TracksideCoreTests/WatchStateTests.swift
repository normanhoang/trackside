import Foundation
import Testing
@testable import TracksideCore

private func decode(_ json: String) throws -> WatchState {
    try JSONDecoder().decode(WatchState.self, from: Data(json.utf8))
}

@Suite struct WatchStateTests {
    @Test func defaults() {
        let s = WatchState()
        #expect(s.lastView == .list)
        #expect(s.directionByStation.isEmpty)
    }

    @Test func emptyObjectDecodesToDefaults() throws {
        #expect(try decode("{}") == WatchState())
    }

    @Test func unknownViewFallsBackToList() throws {
        let s = try decode(#"{"lastView":"grid","directionByStation":{"A15":"S"}}"#)
        #expect(s.lastView == .list)
        #expect(s.directionByStation == ["A15": .south])
    }

    @Test func storeRoundTrip() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedStore(directory: dir)
        #expect(store.watchState == WatchState())
        var s = WatchState()
        s.lastView = .big
        s.directionByStation["A15"] = .south
        store.watchState = s
        #expect(SharedStore(directory: dir).watchState == s)
    }
}
