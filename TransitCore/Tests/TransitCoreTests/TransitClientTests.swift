import Foundation
import Testing
@testable import TransitCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
    return try Data(contentsOf: url)
}

private let capturedAt = ISO8601DateFormatter().date(from: "2026-11-20T02:59:37Z")!

private struct Boom: Error {}

private final class FakeFetcher: HTTPFetching, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [URL: Data]
    private var failing: Set<URL>
    private var failAll: Bool
    private var _requested: [URL] = []

    init(responses: [URL: Data], failing: Set<URL> = [], failAll: Bool = false) {
        self.responses = responses
        self.failing = failing
        self.failAll = failAll
    }

    var requested: Set<URL> { lock.withLock { Set(_requested) } }

    func data(from url: URL) async throws -> Data {
        try lock.withLock {
            _requested.append(url)
            if failAll || failing.contains(url) { throw Boom() }
            guard let d = responses[url] else { throw Boom() }
            return d
        }
    }
}

private func gtfsURL(_ suffix: String = "") -> URL { URL(string: FeedRouter.base + "nyct%2Fgtfs" + suffix)! }

private func allFixtures() throws -> [URL: Data] {
    [
        gtfsURL(): try fixture("nyct_gtfs.pb"),
        gtfsURL("-ace"): try fixture("nyct_gtfs_ace.pb"),
        FeedRouter.alertsURL: try fixture("subway_alerts.json"),
        FeedRouter.pathURL: try fixture("ridepath.json"),
    ]
}

private func tempStore() -> SharedStore {
    SharedStore(directory: FileManager.default.temporaryDirectory
        .appendingPathComponent("TransitClientTests-\(UUID().uuidString)"))
}

private let catalog = StationCatalog.bundled

private func tenthStreet() throws -> Station {
    try #require(catalog.stations.first { $0.mode == .subway && $0.stopIDs.contains("227") })
}

@Suite struct TransitClientTests {
    @Test func subwayRefreshSavesSnapshotAndFetchesOnlyNeededFeeds() async throws {
        let fetcher = FakeFetcher(responses: try allFixtures())
        let store = tempStore()
        let client = TransitClient(fetcher: fetcher, store: store, now: { capturedAt })
        let station = try tenthStreet()

        let snap = try #require(await client.refresh(station))
        #expect(!snap.arrivals.isEmpty)
        #expect(snap.fetchedAt == capturedAt)
        #expect(snap.stationID == station.id)
        #expect(fetcher.requested == [gtfsURL(), FeedRouter.alertsURL])
        #expect(store.snapshot(stationID: station.id)?.fetchedAt == capturedAt)
        #expect(snap.alerts.allSatisfy { !$0.routes.isDisjoint(with: Set(station.routes)) })
    }

    @Test func failedFetchKeepsPreviousSnapshot() async throws {
        let store = tempStore()
        let station = try tenthStreet()
        let good = TransitClient(fetcher: FakeFetcher(responses: try allFixtures()), store: store, now: { capturedAt })
        let first = try #require(await good.refresh(station))

        let later = capturedAt.addingTimeInterval(300)
        let bad = TransitClient(fetcher: FakeFetcher(responses: [:], failAll: true), store: store, now: { later })
        let kept = try #require(await bad.refresh(station))
        #expect(kept.fetchedAt == first.fetchedAt)
        #expect(kept.arrivals == first.arrivals)
        #expect(store.snapshot(stationID: station.id)?.fetchedAt == capturedAt)
    }

    @Test func failureWithNoPreviousSnapshotReturnsNil() async throws {
        let client = TransitClient(fetcher: FakeFetcher(responses: [:], failAll: true), store: tempStore(), now: { capturedAt })
        #expect(await client.refresh(try tenthStreet()) == nil)
    }

    @Test func garbageArrivalFeedKeepsPreviousSnapshot() async throws {
        let store = tempStore()
        let station = try tenthStreet()
        let good = TransitClient(fetcher: FakeFetcher(responses: try allFixtures()), store: store, now: { capturedAt })
        let first = try #require(await good.refresh(station))

        var responses = try allFixtures()
        responses[gtfsURL()] = Data("<html>nope</html>".utf8)
        let bad = TransitClient(fetcher: FakeFetcher(responses: responses), store: store,
                                now: { capturedAt.addingTimeInterval(60) })
        #expect(await bad.refresh(station)?.fetchedAt == first.fetchedAt)
    }

    @Test func pathRefreshFetchesOnlyRidepath() async throws {
        let fetcher = FakeFetcher(responses: try allFixtures())
        let client = TransitClient(fetcher: fetcher, store: tempStore(), now: { capturedAt })
        let chr = try #require(catalog.station(id: "path-CHR"))

        let snap = try #require(await client.refresh(chr))
        #expect(fetcher.requested == [FeedRouter.pathURL])
        #expect(!snap.arrivals.isEmpty)
        #expect(snap.alerts.isEmpty)
        #expect(snap.fetchedAt == capturedAt)
    }

    @Test func pathStationMissingFromJSONIsNoData() async throws {
        let json = Data(#"{"results":[]}"#.utf8)
        let store = tempStore()
        let chr = try #require(catalog.station(id: "path-CHR"))
        let client = TransitClient(fetcher: FakeFetcher(responses: [FeedRouter.pathURL: json]), store: store, now: { capturedAt })
        #expect(await client.refresh(chr) == nil)
        #expect(store.snapshot(stationID: chr.id) == nil)
    }

    @Test func pathStationPresentWithNoTrainsSavesEmptySnapshot() async throws {
        let json = Data(#"{"results":[{"consideredStation":"CHR","destinations":[]}]}"#.utf8)
        let store = tempStore()
        let chr = try #require(catalog.station(id: "path-CHR"))
        let client = TransitClient(fetcher: FakeFetcher(responses: [FeedRouter.pathURL: json]), store: store, now: { capturedAt })
        let snap = try #require(await client.refresh(chr))
        #expect(snap.arrivals.isEmpty)
        #expect(store.snapshot(stationID: chr.id)?.fetchedAt == capturedAt)
    }

    @Test func alertsFailureStillSavesArrivals() async throws {
        let fetcher = FakeFetcher(responses: try allFixtures(), failing: [FeedRouter.alertsURL])
        let store = tempStore()
        let client = TransitClient(fetcher: fetcher, store: store, now: { capturedAt })
        let station = try tenthStreet()
        let snap = try #require(await client.refresh(station))
        #expect(!snap.arrivals.isEmpty)
        #expect(snap.alerts.isEmpty)
        #expect(store.snapshot(stationID: station.id)?.arrivals == snap.arrivals)
    }
}

@Suite struct SharedStoreTests {
    @Test func roundTripsPlacesAndState() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SharedStoreTests-\(UUID().uuidString)")
        let store = SharedStore(directory: dir)
        #expect(store.savedPlaces.isEmpty)
        #expect(store.lastUsedPlaceID == nil)
        #expect(store.lastKnownLocation == nil)

        let place = SavedPlace(name: "Home", latitude: 40.8, longitude: -73.95, stationID: "complex-1", direction: .south)
        store.savedPlaces = [place]
        store.lastUsedPlaceID = place.id
        let loc = CodableLocation(latitude: 40.8, longitude: -73.95, at: capturedAt)
        store.lastKnownLocation = loc

        let reopened = SharedStore(directory: dir)
        #expect(reopened.savedPlaces == [place])
        #expect(reopened.lastUsedPlaceID == place.id)
        #expect(reopened.lastKnownLocation == loc)
        #expect(place.radiusMeters == 241.4)
    }
}
