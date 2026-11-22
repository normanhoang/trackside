import Foundation
import Testing
@testable import TracksideCore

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
        // Metro-North stop "1" is Grand Central; LIRR stop "1" is Albertson (earlier in the catalog).
        let stamford = try #require(catalog.station(id: "mnr-124"))
        let toGCT = Arrival(route: "NH", direction: .north, stopID: "124", tripID: "m", headsign: "",
                            time: railCapturedAt.addingTimeInterval(300), lastStopID: "1")
        let mnrRows = BoardBuilder.rows(snapshot: StationSnapshot(stationID: stamford.id, arrivals: [toGCT],
                                                                  alerts: [], fetchedAt: railCapturedAt),
                                        station: stamford, direction: nil, allowedRoutes: nil, size: .large,
                                        now: railCapturedAt, label: .lastStop, catalog: .bundled)
        #expect(mnrRows.map(\.label) == ["Grand Central"])

        // LIRR route "1" (Babylon) into Penn: LIRR stop "237" is also subway Grand Army Plaza.
        let jamaica = try #require(catalog.station(id: "lirr-102"))
        let toPenn = Arrival(route: "BAB", direction: .north, stopID: "102", tripID: "l", headsign: "",
                             time: railCapturedAt.addingTimeInterval(300), lastStopID: "237")
        let lirrRows = BoardBuilder.rows(snapshot: StationSnapshot(stationID: jamaica.id, arrivals: [toPenn],
                                                                   alerts: [], fetchedAt: railCapturedAt),
                                         station: jamaica, direction: nil, allowedRoutes: nil, size: .large,
                                         now: railCapturedAt, label: .lastStop, catalog: .bundled)
        #expect(lirrRows.map(\.label) == ["Penn Station"])
        #expect(!lirrRows.contains { $0.label == "Albertson" || $0.label == "Grand Army Plaza" })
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
        let t = Int(railCapturedAt.timeIntervalSince1970)
        let json = """
        {"entity":[{"id":"a1","alert":{"active_period":[{"start":\(t - 600),"end":\(t + 600)}],
          "informed_entity":[{"agency_id":"LI","route_id":"12"},{"agency_id":"LI","route_id":"999"}],
          "header_text":{"translation":[{"text":"Some delays","language":"en"}]},
          "transit_realtime.mercury_alert":{"alert_type":"Some Delays"}}}]}
        """
        let alerts = try AlertsParser.activeUnplanned(from: Data(json.utf8), now: railCapturedAt,
                                                      routeMap: RailLines.routeMap(for: .lirr))
        #expect(alerts.count == 1)
        #expect(alerts.first?.routes == ["CTZ"])
    }

    @Test func railCodeColorsStayWithinMode() {
        #expect(RailLines.colorHex(mode: .lirr, code: "BAB") == "#00985F")
        #expect(RailLines.colorHex(mode: .mnr, code: "HUD") == "#009B3A")
        #expect(RailLines.colorHex(mode: .mnr, code: "BAB") == nil)
        #expect(RailLines.colorHex(mode: .subway, code: "1") == nil)
    }

    @Test func railAlertTypesAllowed() {
        for type in ["Some Delays", "Cancellations", "Delays & Cancellations",
                     "Delays", "Expect Delays", "Part Suspended", "Suspended"] {
            #expect(AlertsParser.allowedTypes.contains(type), "\(type)")
        }
        for type in ["Planned Work", "Schedule", "Notice", "Extra Service"] {
            #expect(!AlertsParser.allowedTypes.contains(type), "\(type)")
        }
    }

    // MARK: Canceled trips and skipped stops (R15)

    /// One normal trip, one CANCELED trip, one trip that SKIPs `stop`; all served at `stop` at now + 5 min.
    private func cancelFeed(stop: String, routeID: String, last: String) throws -> Data {
        func trip(_ id: String, canceled: Bool = false, skip: Bool = false) -> TransitRealtime_FeedEntity {
            var e = TransitRealtime_FeedEntity()
            e.id = id
            e.tripUpdate.trip.tripID = id
            e.tripUpdate.trip.routeID = routeID
            if canceled { e.tripUpdate.trip.scheduleRelationship = .canceled }
            var here = TransitRealtime_TripUpdate.StopTimeUpdate()
            here.stopID = stop
            here.arrival.time = Int64(railCapturedAt.timeIntervalSince1970) + 300
            here.departure.time = here.arrival.time
            if skip { here.scheduleRelationship = .skipped }
            var end = TransitRealtime_TripUpdate.StopTimeUpdate()
            end.stopID = last
            end.arrival.time = here.arrival.time + 600
            e.tripUpdate.stopTimeUpdate = [here, end]
            return e
        }
        var feed = TransitRealtime_FeedMessage()
        feed.header.gtfsRealtimeVersion = "2.0"
        feed.entity = [trip("ok"), trip("canceled", canceled: true), trip("skipped", skip: true)]
        return try feed.serializedData()
    }

    @Test func railDropsCanceledTripsAndSkippedStops() throws {
        let data = try cancelFeed(stop: "102", routeID: "1", last: "237")
        let a = try RailFeedParser.arrivals(from: data, mode: .lirr, stopIDs: ["102"], now: railCapturedAt)
        #expect(a.map(\.tripID) == ["ok"])
    }

    @Test func subwayDropsCanceledTripsAndSkippedStops() throws {
        let data = try cancelFeed(stop: "227S", routeID: "2", last: "247S")
        let a = try SubwayFeedParser.arrivals(from: data, stopIDs: ["227"], now: railCapturedAt)
        #expect(a.map(\.tripID) == ["ok"])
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
