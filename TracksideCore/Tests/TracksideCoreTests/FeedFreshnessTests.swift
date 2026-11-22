import Foundation
import Testing
@testable import TracksideCore

private let now = ISO8601DateFormatter().date(from: "2026-11-20T03:00:00Z")!
private let catalog = StationCatalog.bundled

/// Counts requests per URL; serves fixed responses.
private final class CountingFetcher: HTTPFetching, @unchecked Sendable {
    private let lock = NSLock()
    private let responses: [URL: Data]
    private var counts: [URL: Int] = [:]

    init(responses: [URL: Data]) { self.responses = responses }

    func count(_ url: URL) -> Int { lock.withLock { counts[url, default: 0] } }

    func data(from url: URL) async throws -> Data {
        try await Task.sleep(nanoseconds: 10_000_000)   // let concurrent refreshes overlap
        return try lock.withLock {
            counts[url, default: 0] += 1
            guard let d = responses[url] else { throw URLError(.fileDoesNotExist) }
            return d
        }
    }
}

private func tempStore() -> SharedStore {
    SharedStore(directory: FileManager.default.temporaryDirectory
        .appendingPathComponent("FeedFreshnessTests-\(UUID().uuidString)"))
}

/// A feed whose header is `age` seconds old, with one trip stopping at each of `stops` in 5 min.
private func feed(age: TimeInterval, stops: [String], routeID: String, last: String) throws -> Data {
    var feed = TransitRealtime_FeedMessage()
    feed.header.gtfsRealtimeVersion = "2.0"
    feed.header.timestamp = UInt64(now.timeIntervalSince1970 - age)
    feed.entity = stops.enumerated().map { i, stop in
        var e = TransitRealtime_FeedEntity()
        e.id = "t\(i)"
        e.tripUpdate.trip.tripID = "t\(i)"
        e.tripUpdate.trip.routeID = routeID
        var here = TransitRealtime_TripUpdate.StopTimeUpdate()
        here.stopID = stop
        here.arrival.time = Int64(now.timeIntervalSince1970) + 300
        here.departure.time = here.arrival.time
        var end = TransitRealtime_TripUpdate.StopTimeUpdate()
        end.stopID = last
        end.arrival.time = here.arrival.time + 600
        e.tripUpdate.stopTimeUpdate = [here, end]
        return e
    }
    return try feed.serializedData()
}

private func subwayStation(feeds: Int) throws -> Station {
    try #require(catalog.stations.first { $0.mode == .subway && FeedRouter.subwayFeeds(for: $0.routes).count == feeds })
}

@Suite struct FeedFreshnessTests {
    // MARK: I1: freshness measures the feed's own timestamp

    @Test func subwayFeedFiveMinutesOldIsEstimated() async throws {
        let station = try subwayStation(feeds: 1)
        let url = try #require(FeedRouter.subwayFeeds(for: station.routes).first)
        let data = try feed(age: 300, stops: [station.stopIDs[0] + "N"], routeID: station.routes[0], last: "XXXN")
        let client = TransitClient(fetcher: CountingFetcher(responses: [url: data]), store: tempStore(), now: { now })
        let snap = try #require(await client.refresh(station))
        #expect(!snap.arrivals.isEmpty)
        #expect(snap.fetchedAt == now - 300)
        #expect(FreshnessPolicy.state(fetchedAt: snap.fetchedAt, now: now) == .estimated)
    }

    @Test func mergedSubwayFeedsUseOldestHeader() async throws {
        let station = try subwayStation(feeds: 2)
        let urls = Array(FeedRouter.subwayFeeds(for: station.routes))
        let stop = station.stopIDs[0] + "S"
        let client = TransitClient(fetcher: CountingFetcher(responses: [
            urls[0]: try feed(age: 60, stops: [stop], routeID: station.routes[0], last: "XXXS"),
            urls[1]: try feed(age: 400, stops: [stop], routeID: station.routes[0], last: "XXXS"),
        ]), store: tempStore(), now: { now })
        let snap = try #require(await client.refresh(station))
        #expect(snap.fetchedAt == now - 400)
    }

    @Test func futureHeaderIsCappedAtNow() async throws {
        let station = try subwayStation(feeds: 1)
        let url = try #require(FeedRouter.subwayFeeds(for: station.routes).first)
        let data = try feed(age: -90, stops: [station.stopIDs[0] + "N"], routeID: station.routes[0], last: "XXXN")
        let client = TransitClient(fetcher: CountingFetcher(responses: [url: data]), store: tempStore(), now: { now })
        #expect(await client.refresh(station)?.fetchedAt == now)
    }

    @Test func railFeedFiveMinutesOldIsEstimated() async throws {
        let penn = try #require(catalog.station(id: "lirr-237"))
        let url = try #require(FeedRouter.railFeed(for: .lirr))
        let data = try feed(age: 300, stops: ["237"], routeID: "1", last: "102")
        let client = TransitClient(fetcher: CountingFetcher(responses: [url: data]), store: tempStore(), now: { now })
        let snap = try #require(await client.refresh(penn))
        #expect(!snap.arrivals.isEmpty)
        #expect(FreshnessPolicy.state(fetchedAt: snap.fetchedAt, now: now) == .estimated)
    }

    // MARK: I2: subway feeds and alerts go through FeedCache

    @Test func threeStationsOnOneLineFetchEachFeedOnce() async throws {
        let gtfs = URL(string: FeedRouter.base + "nyct%2Fgtfs")!
        let stations = Array(catalog.stations.filter {
            $0.mode == .subway && FeedRouter.subwayFeeds(for: $0.routes) == [gtfs]
        }.prefix(3))
        try #require(stations.count == 3)
        let fetcher = CountingFetcher(responses: [
            gtfs: try feed(age: 10, stops: stations.map { $0.stopIDs[0] + "N" }, routeID: "1", last: "XXXN"),
            FeedRouter.alertsURL: Data(#"{"entity":[]}"#.utf8),
        ])
        let client = TransitClient(fetcher: fetcher, store: tempStore(), now: { now })
        async let a = client.refresh(stations[0])
        async let b = client.refresh(stations[1])
        let (snapA, snapB) = await (a, b)
        let snapC = await client.refresh(stations[2])
        #expect(snapA != nil && snapB != nil && snapC != nil)
        #expect(fetcher.count(gtfs) == 1)
        #expect(fetcher.count(FeedRouter.alertsURL) == 1)
    }

    @Test func badAlertEntityIsSkipped() throws {
        let json = """
        {"entity":[
         {"id":"bad","alert":{"active_period":"oops"}},
         {"alert":{"active_period":[{"start":1}]}},
         {"id":"good","alert":{"active_period":[{"start":1}],
           "informed_entity":[{"route_id":"E"}],
           "header_text":{"translation":[{"text":"E delayed","language":"en"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Delays"}}}]}
        """
        let out = try AlertsParser.activeUnplanned(from: Data(json.utf8), now: Date(timeIntervalSince1970: 500))
        #expect(out.map(\.id) == ["good"])
    }
}
