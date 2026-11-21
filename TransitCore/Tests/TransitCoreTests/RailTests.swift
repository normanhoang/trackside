import Foundation
import Testing
@testable import TransitCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
    return try Data(contentsOf: url)
}

/// lirr_gtfs.pb, mnr_gtfs.pb and the rail alert files were captured at this moment.
private let railCapturedAt = ISO8601DateFormatter().date(from: "2026-11-21T18:08:27Z")!
private func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

private let catalog = StationCatalog.bundled
private let lirrCodes: Set<String> = ["BAB", "HEM", "OB", "RON", "MTK", "LB", "FR", "WH", "PW", "PJ", "BP", "CTZ", "GP"]

private func lirr(_ stops: Set<String>) throws -> [Arrival] {
    try RailFeedParser.arrivals(from: fixture("lirr_gtfs.pb"), mode: .lirr, stopIDs: stops, now: railCapturedAt)
}
private func mnr(_ stops: Set<String>) throws -> [Arrival] {
    try RailFeedParser.arrivals(from: fixture("mnr_gtfs.pb"), mode: .mnr, stopIDs: stops, now: railCapturedAt)
}
private func lastStopName(_ a: Arrival, mode: Mode) -> String? {
    guard let last = a.lastStopID else { return nil }
    return catalog.stations.first { $0.mode == mode && $0.stopIDs.contains(last) }?.name
}

/// Counts every request per URL; serves fixed responses.
private final class CountingFetcher: HTTPFetching, @unchecked Sendable {
    private let lock = NSLock()
    private let responses: [URL: Data]
    private let failAll: Bool
    private var counts: [URL: Int] = [:]

    init(responses: [URL: Data], failAll: Bool = false) {
        self.responses = responses
        self.failAll = failAll
    }

    func count(_ url: URL) -> Int { lock.withLock { counts[url, default: 0] } }

    func data(from url: URL) async throws -> Data {
        try await Task.sleep(nanoseconds: 20_000_000)   // let concurrent refreshes overlap
        return try lock.withLock {
            counts[url, default: 0] += 1
            if failAll { throw URLError(.notConnectedToInternet) }
            guard let d = responses[url] else { throw URLError(.fileDoesNotExist) }
            return d
        }
    }
}

private func tempStore() -> SharedStore {
    SharedStore(directory: FileManager.default.temporaryDirectory
        .appendingPathComponent("RailTests-\(UUID().uuidString)"))
}

@Suite struct RailTests {
    // MARK: Parser

    @Test func lirrPennDepartures() throws {
        let a = try lirr(["237"])
        #expect(a.count == 14)
        let first = try #require(a.first)
        #expect(first.route == "RON")
        #expect(first.time == at("2026-11-21T18:19:00Z"))
        #expect(first.track == "19")
        #expect(first.direction == .south)
        #expect(lastStopName(first, mode: .lirr) == "Ronkonkoma")
    }

    @Test func lirrJamaicaBothDirections() throws {
        let a = try lirr(["102"])
        #expect(a.count == 55)
        let firstFour = a.prefix(4).map { "\($0.time.timeIntervalSince1970) \($0.route) \($0.track ?? "-") \($0.direction.rawValue)" }
        #expect(firstFour == [
            "\(at("2026-11-21T18:11:13Z").timeIntervalSince1970) RON 8 S",
            "\(at("2026-11-21T18:13:33Z").timeIntervalSince1970) RON 1 N",
            "\(at("2026-11-21T18:14:49Z").timeIntervalSince1970) WH 7 S",
            "\(at("2026-11-21T18:15:00Z").timeIntervalSince1970) CTZ 12 N",
        ])
    }

    @Test func lirrArrivalsUseBranchCodes() throws {
        let a = try lirr(["102"])
        #expect(!a.isEmpty)
        #expect(a.allSatisfy { lirrCodes.contains($0.route) })
        #expect(a.allSatisfy { $0.colorHex != nil })
    }

    @Test func lirrSkipsTripsWithUnknownRoute() throws {
        let allStops = Set(catalog.stations.filter { $0.mode == .lirr }.flatMap(\.stopIDs))
        let a = try lirr(allStops)
        #expect(!a.isEmpty)
        #expect(a.allSatisfy { !$0.route.isEmpty && lirrCodes.contains($0.route) })
    }

    @Test func terminalShowsNoArrivingTrains() throws {
        #expect(try lirr(["237"]).allSatisfy { $0.lastStopID != "237" })
        #expect(try mnr(["1"]).allSatisfy { $0.lastStopID != "1" })
    }

    @Test func mnrGrandCentralDepartures() throws {
        let a = try mnr(["1"])
        #expect(a.count == 67)
        let first = try #require(a.first)
        #expect(first.route == "HAR")
        #expect(first.time == at("2026-11-21T18:14:00Z"))
        #expect(first.track == "106")
        #expect(first.direction == .south)
        #expect(lastStopName(first, mode: .mnr) == "Southeast")
    }

    @Test func mnrDirectionFromGrandCentral() throws {
        let a = try mnr(["124"])
        try #require(a.count >= 2)
        #expect(a[0].route == "NH")
        #expect(a[0].time == at("2026-11-21T18:22:00Z"))
        #expect(a[0].track == "5")
        #expect(a[0].direction == .north)
        #expect(a[1].route == "NH")
        #expect(a[1].time == at("2026-11-21T18:26:00Z"))
        #expect(a[1].track == "2")
        #expect(a[1].direction == .south)
    }

    @Test func mnrDropsDepartedStops() throws {
        #expect(try mnr(["131"]).allSatisfy { $0.tripID != "3272099" })
    }

    // MARK: Catalog

    @Test func railLastStopNamesStayWithinMode() throws {
        #expect(catalog.station(id: "lirr-1")?.name == "Albertson")
        #expect(catalog.station(id: "mnr-1")?.name == "Grand Central")
        let toGCT = try #require(try mnr(["124"]).first { $0.lastStopID == "1" })
        #expect(lastStopName(toGCT, mode: .mnr) == "Grand Central")
    }

    @Test func railCatalogStations() throws {
        let penn = try #require(catalog.station(id: "lirr-237"))
        #expect(penn.name == "Penn Station")
        #expect(penn.mode == .lirr)
        let jamaica = try #require(catalog.station(id: "lirr-102"))
        #expect(Set(["BAB", "RON", "WH"]).isSubset(of: Set(jamaica.routes)))
        let gct = try #require(catalog.station(id: "mnr-1"))
        #expect(Set(["HUD", "HAR", "NH"]).isSubset(of: Set(gct.routes)))
        #expect(gct.northLabel == "To the city")
        #expect(gct.southLabel == "From the city")
        #expect(catalog.stations.filter { $0.mode.isRail }.allSatisfy { !$0.routes.isEmpty })
    }

    // MARK: Alerts, model

    @Test func railAlertsMapToBranchCodes() throws {
        let map = Dictionary(uniqueKeysWithValues: (1...13).compactMap { id -> (String, String)? in
            RailLines.line(mode: .lirr, routeID: String(id)).map { (String(id), $0.code) }
        })
        let alerts = try AlertsParser.activeUnplanned(from: fixture("lirr_alerts.json"), now: railCapturedAt,
                                                      routeMap: map)
        #expect(alerts.allSatisfy { $0.routes.isSubset(of: lirrCodes) })
        #expect(RailLines.line(mode: .lirr, routeID: "12")?.code == "CTZ")
    }

    @Test func arrivalWithoutTrackDecodes() throws {
        let json = #"{"route":"PW","direction":"S","stopID":"237","tripID":"t","headsign":"","time":0}"#
        let a = try JSONDecoder().decode(Arrival.self, from: Data(json.utf8))
        #expect(a.track == nil)
    }

    // MARK: Client

    private func railResponses() throws -> [URL: Data] {
        [
            try #require(FeedRouter.railFeed(for: .lirr)): try fixture("lirr_gtfs.pb"),
            try #require(FeedRouter.railAlerts(for: .lirr)): try fixture("lirr_alerts.json"),
        ]
    }

    @Test func railRefreshSharesOneDownload() async throws {
        let fetcher = CountingFetcher(responses: try railResponses())
        let store = tempStore()
        let client = TransitClient(fetcher: fetcher, store: store, now: { railCapturedAt })
        let penn = try #require(catalog.station(id: "lirr-237"))
        let jamaica = try #require(catalog.station(id: "lirr-102"))

        async let a = client.refresh(penn)
        async let b = client.refresh(jamaica)
        let (snapA, snapB) = await (a, b)

        #expect(fetcher.count(try #require(FeedRouter.railFeed(for: .lirr))) == 1)
        #expect(snapA?.arrivals.isEmpty == false)
        #expect(snapB?.arrivals.isEmpty == false)
        #expect(store.snapshot(stationID: "lirr-237") != nil)
        #expect(store.snapshot(stationID: "lirr-102") != nil)
    }

    @Test func railRefreshFailureKeepsSnapshot() async throws {
        let store = tempStore()
        let penn = try #require(catalog.station(id: "lirr-237"))
        let good = TransitClient(fetcher: CountingFetcher(responses: try railResponses()), store: store,
                                 now: { railCapturedAt })
        let saved = try #require(await good.refresh(penn))

        let bad = TransitClient(fetcher: CountingFetcher(responses: [:], failAll: true), store: store,
                                now: { railCapturedAt.addingTimeInterval(60) })
        let kept = try #require(await bad.refresh(penn))
        #expect(kept.fetchedAt == saved.fetchedAt)
        #expect(kept.arrivals == saved.arrivals)
    }
}
