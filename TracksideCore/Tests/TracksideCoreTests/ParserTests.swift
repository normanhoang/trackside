import Foundation
import Testing
@testable import TracksideCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
    return try Data(contentsOf: url)
}

/// All fixtures were captured in one batch; CAPTURED.txt holds the UTC time.
private func capturedAt() throws -> Date {
    let text = String(decoding: try fixture("CAPTURED.txt"), as: UTF8.self)
    let line = try #require(text.split(separator: "\n").first)
    let stamp = try #require(line.split(separator: " ").last)
    return try #require(ISO8601DateFormatter().date(from: String(stamp)))
}

@Suite struct ParserTests {
    @Test func subwayArrivalsCarryLastStop() throws {
        let now = try capturedAt()
        let south = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["227"], now: now)
            .filter { $0.direction == .south }
        let twos = south.filter { $0.route == "2" }
        let threes = south.filter { $0.route == "3" }
        #expect(!twos.isEmpty)
        #expect(twos.allSatisfy { $0.lastStopID == "247" })
        #expect(threes.contains { $0.lastStopID == "257" })
    }

    /// Like the railroads: a train ending its trip here is not a departure (Flatbush Av is the 2/5 terminal).
    @Test func subwayTerminalShowsNoArrivingTrains() throws {
        let now = try capturedAt()
        let arrivals = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["247"], now: now)
        #expect(!arrivals.isEmpty)
        #expect(arrivals.allSatisfy { $0.lastStopID != "247" })
        #expect(arrivals.allSatisfy { $0.direction == .north })
    }

    @Test func arrivalJSONWithoutLastStopDecodesNil() throws {
        let json = #"{"route":"1","direction":"N","stopID":"101","tripID":"t","headsign":"","time":100}"#
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        let a = try d.decode(Arrival.self, from: Data(json.utf8))
        #expect(a.lastStopID == nil)
    }

    @Test func subwayArrivalsAtOneTenthStreet() throws {
        let now = try capturedAt()
        let arrivals = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["227"], now: now)
        #expect(!arrivals.isEmpty)
        for a in arrivals {
            #expect(a.time > now)
            #expect(a.stopID == "227")
        }
        #expect(arrivals.contains { $0.direction == .north })
        #expect(arrivals.contains { $0.direction == .south })
    }

    @Test func subwayOnlyRequestedStops() throws {
        let now = try capturedAt()
        let none = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["NOPE"], now: now)
        #expect(none.isEmpty)
    }

    @Test func subwayRoutesAreNormalized() throws {
        let now = try capturedAt()
        let all = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["101", "227", "631", "701"], now: now)
        #expect(!all.isEmpty)
        for a in all { #expect(!["6X", "7X", "FX", "SS"].contains(a.route)) }
    }

    @Test func duplicateTripCountedOnce() throws {
        let now = try capturedAt()
        let list = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: ["227"], now: now)
        let merged = SubwayFeedParser.merge([list, list])
        #expect(merged.count == list.count)
        #expect(merged.map(\.time) == merged.map(\.time).sorted())
    }

    @Test func mergeSortsAcrossLists() {
        let t = Date(timeIntervalSince1970: 1_000)
        func a(_ trip: String, _ s: Double) -> Arrival {
            Arrival(route: "2", direction: .north, stopID: "227", tripID: trip, headsign: "", time: t + s)
        }
        let merged = SubwayFeedParser.merge([[a("x", 300), a("y", 100)], [a("z", 200), a("x", 300)]])
        #expect(merged.map(\.tripID) == ["y", "z", "x"])
    }

    @Test func pathChristopherStreet() throws {
        let fetched = try capturedAt()
        let out = try PathFeedParser.arrivals(from: fixture("ridepath.json"), stationCodes: ["CHR"], fetchedAt: fetched)
        let list = try #require(out["CHR"])
        #expect(!list.isEmpty)
        #expect(list.contains { $0.direction == .north })
        #expect(list.contains { $0.direction == .south })
        for a in list {
            #expect(a.time >= fetched)
            #expect(!a.headsign.isEmpty)
            #expect(a.colorHex != nil)
            #expect(a.stopID == "CHR")
        }
    }

    @Test func pathParsesStringSecondsAndLabels() throws {
        let json = """
        {"results":[{"consideredStation":"CHR","destinations":[
          {"label":"ToNY","messages":[{"target":"33S","secondsToArrival":"272","lineColor":"FF9900","headSign":"33rd Street","lastUpdated":"x"}]},
          {"label":"ToNJ","messages":[{"target":"NWK","secondsToArrival":"0","lineColor":"D93A30","headSign":"Newark","lastUpdated":"x"}]}]}]}
        """
        let fetched = Date(timeIntervalSince1970: 5_000)
        let out = try PathFeedParser.arrivals(from: Data(json.utf8), stationCodes: ["CHR", "HOB"], fetchedAt: fetched)
        #expect(out["HOB"] == nil)
        let list = try #require(out["CHR"])
        let ny = try #require(list.first { $0.direction == .north })
        #expect(ny.time == fetched + 272)
        #expect(ny.route == "33S")
        #expect(ny.headsign == "33rd Street")
        #expect(ny.colorHex == "FF9900")
        let nj = try #require(list.first { $0.direction == .south })
        #expect(nj.time == fetched)
        #expect(nj.route == "NWK")
    }

    @Test func pathMissingCodeIsAbsentKey() throws {
        let out = try PathFeedParser.arrivals(from: fixture("ridepath.json"), stationCodes: ["ZZZ"], fetchedAt: Date())
        #expect(out["ZZZ"] == nil)
    }

    @Test func pathHTMLBodyThrows() {
        #expect(throws: (any Error).self) {
            try PathFeedParser.arrivals(from: Data("<html>".utf8), stationCodes: ["CHR"], fetchedAt: Date())
        }
    }

    @Test func alertsFixtureOnlyActiveUnplanned() throws {
        let now = try capturedAt()
        let alerts = try AlertsParser.activeUnplanned(from: fixture("subway_alerts.json"), now: now)
        let allowed: Set<String> = ["Delays", "Expect Delays", "Part Suspended", "Suspended"]
        #expect(!alerts.isEmpty)
        for a in alerts {
            #expect(allowed.contains(a.type))
            #expect(!a.header.isEmpty)
        }
    }

    @Test func alertsMiniFixture() throws {
        let json = """
        {"entity":[
         {"id":"a","alert":{"active_period":[{"start":100}],
           "informed_entity":[{"route_id":"A"}],
           "header_text":{"translation":[{"text":"<p>x</p>","language":"en-html"},{"text":"plain","language":"en"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Planned - Part Suspended"}}},
         {"id":"b","alert":{"active_period":[{"start":100}],
           "informed_entity":[{"route_id":"E"},{"route_id":"F"},{"agency_id":"MTASBWY"}],
           "header_text":{"translation":[{"text":"E and F delayed","language":"en"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Delays"}}},
         {"id":"c","alert":{"active_period":[{"start":9999}],
           "informed_entity":[{"route_id":"G"}],
           "header_text":{"translation":[{"text":"future","language":"en"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Delays"}}},
         {"id":"d","alert":{"active_period":[{"start":100,"end":200}],
           "informed_entity":[{"route_id":"L"}],
           "header_text":{"translation":[{"text":"ended","language":"en"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Suspended"}}}
        ]}
        """
        let out = try AlertsParser.activeUnplanned(from: Data(json.utf8), now: Date(timeIntervalSince1970: 500))
        #expect(out.count == 1)
        #expect(out[0].id == "b")
        #expect(out[0].type == "Delays")
        #expect(out[0].header == "E and F delayed")
        #expect(out[0].routes == ["E", "F"])
    }

    @Test func alertsHeaderFallsBackToFirstTranslation() throws {
        let json = """
        {"entity":[{"id":"b","alert":{"active_period":[{"start":1}],
           "informed_entity":[{"route_id":"E"}],
           "header_text":{"translation":[{"text":"hola","language":"es"}]},
           "transit_realtime.mercury_alert":{"alert_type":"Expect Delays"}}}]}
        """
        let out = try AlertsParser.activeUnplanned(from: Data(json.utf8), now: Date(timeIntervalSince1970: 500))
        #expect(out.first?.header == "hola")
    }

    @Test func pathPresentButEmptyStationHasEmptyList() throws {
        let json = """
        {"results":[
          {"consideredStation":"CHR","destinations":[]},
          {"consideredStation":"HOB","destinations":[{"label":"ToNY","messages":[
            {"target":"WTC","secondsToArrival":"soon","lineColor":"D93A30","headSign":"WTC"}]}]}]}
        """
        let out = try PathFeedParser.arrivals(from: Data(json.utf8), stationCodes: ["CHR", "HOB", "NWK"], fetchedAt: Date())
        #expect(out["CHR"] == [])
        #expect(out["HOB"] == [])
        #expect(out["NWK"] == nil)
    }

    @Test func subwayAliasRoutesAreMapped() throws {
        func update(_ route: String, _ stop: String) -> TransitRealtime_FeedEntity {
            var trip = TransitRealtime_TripDescriptor()
            trip.tripID = "trip-\(route)"
            trip.routeID = route
            var event = TransitRealtime_TripUpdate.StopTimeEvent()
            event.time = 4_000_000_000
            var stu = TransitRealtime_TripUpdate.StopTimeUpdate()
            stu.stopID = stop
            stu.arrival = event
            var tu = TransitRealtime_TripUpdate()
            tu.trip = trip
            var end = stu   // a later stop, so `stop` isn't where the trip ends
            end.stopID = "X99" + String(stop.suffix(1))
            tu.stopTimeUpdate = [stu, end]
            var e = TransitRealtime_FeedEntity()
            e.id = route
            e.tripUpdate = tu
            return e
        }
        var feed = TransitRealtime_FeedMessage()
        feed.header.gtfsRealtimeVersion = "2.0"
        feed.entity = [update("6X", "601S"), update("7X", "701N"), update("FX", "B06N"), update("SS", "S31S")]
        let data = try feed.serializedData()
        let out = try SubwayFeedParser.arrivals(from: data, stopIDs: ["601", "701", "B06", "S31"], now: Date())
        let routeByStop = Dictionary(uniqueKeysWithValues: out.map { ($0.stopID, $0.route) })
        #expect(routeByStop == ["601": "6", "701": "7", "B06": "F", "S31": "SI"])
    }
}

// C1: a PATH countdown is measured from its message's `lastUpdated`, not from download time.
@Suite struct PathLastUpdatedTests {
    @Test func parsesSixDigitFractionAndOffset() throws {
        let d = try #require(PathFeedParser.parseTimestamp("2026-11-19T18:06:27.981959-05:00"))
        let whole = try #require(ISO8601DateFormatter().date(from: "2026-11-19T23:06:27Z"))
        #expect(abs(d.timeIntervalSince(whole) - 0.981959) < 1e-5)
        #expect(PathFeedParser.parseTimestamp("2026-11-19T23:06:27Z") == whole)
        #expect(PathFeedParser.parseTimestamp("x") == nil)
        #expect(PathFeedParser.parseTimestamp("") == nil)
    }

    @Test func christopherStreetFirstTrainIsLastUpdatedPlusSeconds() throws {
        let fetched = try capturedAt()
        let list = try #require(try PathFeedParser.arrivals(from: fixture("ridepath.json"),
                                                            stationCodes: ["CHR"], fetchedAt: fetched)["CHR"])
        // Fixture: ToNJ JSQ "104" with lastUpdated 2026-11-19T21:58:15.714771-05:00.
        let updated = try #require(PathFeedParser.parseTimestamp("2026-11-19T21:58:15.714771-05:00"))
        let first = try #require(list.first)
        #expect(first.route == "JSQ")
        #expect(first.time == updated + 104)
        #expect(first.time != fetched + 104)
    }

    @Test func unparseableLastUpdatedFallsBackToFetchedAt() throws {
        let json = """
        {"results":[{"consideredStation":"CHR","destinations":[{"label":"ToNY","messages":[
          {"target":"33S","secondsToArrival":"60","lineColor":"FF9900","headSign":"33rd Street","lastUpdated":"garbage"},
          {"target":"33S","secondsToArrival":"120","lineColor":"FF9900","headSign":"33rd Street"}]}]}]}
        """
        let fetched = Date(timeIntervalSince1970: 5_000)
        let result = try PathFeedParser.parse(from: Data(json.utf8), stationCodes: ["CHR"], fetchedAt: fetched)
        #expect(result.arrivals["CHR"]?.map(\.time) == [fetched + 60, fetched + 120])
        #expect(result.oldestUpdate["CHR"] == nil)
    }

    @Test func oldestUpdatePerStation() throws {
        let result = try PathFeedParser.parse(from: fixture("ridepath.json"), stationCodes: ["CHR"],
                                              fetchedAt: try capturedAt())
        #expect(result.oldestUpdate["CHR"] == PathFeedParser.parseTimestamp("2026-11-19T21:58:15.714771-05:00"))
    }
}
