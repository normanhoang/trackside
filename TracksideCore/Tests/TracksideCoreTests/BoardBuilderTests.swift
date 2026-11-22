import Foundation
import Testing
@testable import TracksideCore

private let now = ISO8601DateFormatter().date(from: "2026-11-20T02:59:37Z")!

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: "Fixtures/\(name)", withExtension: nil))
    return try Data(contentsOf: url)
}

private func at(_ min: Double) -> Date { now.addingTimeInterval(min * 60) }

private func arr(_ route: String, _ dir: Direction, _ min: Double, stop: String = "S1",
                 head: String = "", color: String? = nil) -> Arrival {
    Arrival(route: route, direction: dir, stopID: stop, tripID: "\(route)\(dir)\(min)",
            headsign: head, time: at(min), colorHex: color)
}

private let station = Station(id: "t", name: "T", mode: .subway, stopIDs: ["S1"], routes: ["1", "2", "3"],
                              latitude: 0, longitude: 0, northLabel: "Uptown", southLabel: "Downtown")

private func snap(_ arrivals: [Arrival], alerts: [ServiceAlert] = []) -> StationSnapshot {
    StationSnapshot(stationID: "t", arrivals: arrivals, alerts: alerts, fetchedAt: now)
}

private func build(_ s: StationSnapshot, st: Station = station, dir: Direction? = nil,
                   routes: Set<String>? = nil, size: WidgetSize = .large) -> [BoardRow] {
    BoardBuilder.rows(snapshot: s, station: st, direction: dir, allowedRoutes: routes, size: size, now: now)
}

@Suite struct BoardBuilderTests {
    let mixed = [
        arr("1", .north, 2), arr("1", .north, 8), arr("1", .south, 4),
        arr("2", .south, 3), arr("2", .south, 9), arr("2", .north, 5),
        arr("3", .south, 6), arr("3", .north, 7),
    ]

    @Test func pinnedSouthAndAllowedTwoReturnsOnlyTwoDowntown() {
        let rows = build(snap(mixed), dir: .south, routes: ["2"])
        #expect(rows.count == 1)
        #expect(rows[0].route == "2")
        #expect(rows[0].direction == .south)
        #expect(rows[0].label == "Downtown")
        #expect(rows[0].times == [at(3), at(9)])
    }

    @Test func nilDirectionReturnsBoth() {
        let rows = build(snap(mixed), routes: ["1"])
        #expect(Set(rows.map(\.direction)) == [.north, .south])
        #expect(rows.count == 2)
    }

    @Test func mediumCapIsFourOrderedBySoonest() {
        let rows = build(snap(mixed), size: .medium)
        #expect(rows.count == 4)
        #expect(rows.map { $0.times[0] } == [at(2), at(3), at(4), at(5)])
    }

    @Test func capsPerSize() {
        let s = snap(mixed)
        #expect(build(s, size: .small).count == 3)
        #expect(build(s, size: .large).count == 4)
    }

    @Test func circularReturnsOne() {
        let rows = build(snap(mixed), size: .circular)
        #expect(rows.count == 1)
        #expect(rows[0].times[0] == at(2))
    }

    @Test func rectangularReturnsTwo() {
        #expect(build(snap(mixed), size: .rectangular).count == 2)
    }

    @Test func pastTimesExcludedAndTimesCappedAtThree() {
        let s = snap([arr("1", .north, -1), arr("1", .north, 1), arr("1", .north, 2),
                      arr("1", .north, 3), arr("1", .north, 4)])
        let rows = build(s)
        #expect(rows[0].times == [at(1), at(2), at(3)])
    }

    @Test func noUpcomingTrainsShowsPlaceholderRow() {
        let rows = build(snap([arr("1", .north, -5)]))
        #expect(rows == [BoardRow(route: "", direction: .north, label: "No trains",
                                  times: [], hasAlert: false, colorHex: nil)])
        #expect(build(snap([])).count == 1)
        // filtered to nothing also yields the placeholder
        #expect(build(snap(mixed), routes: ["7"]).first?.label == "No trains")
    }

    @Test func alertSetsHasAlertOnlyOnMatchingRoute() {
        let alert = ServiceAlert(id: "a", type: "Delays", header: "h", routes: ["3"])
        let rows = build(snap(mixed, alerts: [alert]), routes: ["1", "3"])
        #expect(rows.count == 4)
        #expect(rows.filter(\.hasAlert).map(\.route) == ["3", "3"])
    }

    @Test func stopLabelsUsedPerPlatformWithFallback() {
        let st = Station(id: "t", name: "T", mode: .subway, stopIDs: ["S1", "S2"], routes: ["7"],
                         latitude: 0, longitude: 0, northLabel: "Uptown", southLabel: "Downtown",
                         stopLabels: ["S1": ["Queens", "Hudson Yards"]])
        let rows = build(snap([arr("7", .north, 1, stop: "S1"), arr("7", .south, 2, stop: "S1"),
                               arr("1", .north, 3, stop: "S2")]), st: st)
        #expect(rows.map(\.label) == ["Queens", "Hudson Yards", "Uptown"])
    }

    @Test func pathRowsUseHeadsignAndColor() {
        let st = Station(id: "path-CHR", name: "Christopher", mode: .path, stopIDs: ["CHR"],
                         routes: ["33S", "HOB"], latitude: 0, longitude: 0,
                         northLabel: "To NY", southLabel: "To NJ")
        let rows = build(snap([arr("33S", .north, 2, head: "33rd Street", color: "D93A30"),
                               arr("HOB", .south, 4, head: "Hoboken", color: "4D92FB")]), st: st)
        #expect(rows.map(\.label) == ["33rd Street", "Hoboken"])
        #expect(rows.map(\.colorHex) == ["D93A30", "4D92FB"])
    }

    @Test func timesSquareSevenTrainLabels() throws {
        let cat = StationCatalog.bundled
        let st = try #require(cat.station(id: "complex-611"))
        let stops = Set(st.stopIDs)
        let a = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: stops, now: now)
        let b = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs_ace.pb"), stopIDs: stops, now: now)
        let s = StationSnapshot(stationID: st.id, arrivals: SubwayFeedParser.merge([a, b]), alerts: [], fetchedAt: now)
        let sevens = BoardBuilder.rows(snapshot: s, station: st, direction: nil, allowedRoutes: ["7"],
                                       size: .large, now: now)
        #expect(!sevens.isEmpty)
        for r in sevens {
            #expect(r.label == (r.direction == .north ? "Queens" : "Hudson Yards"))
        }
    }

    @Test func lastStopLabelsUseCatalogNameAndSplitRows() {
        func a(_ route: String, _ min: Double, last: String?) -> Arrival {
            Arrival(route: route, direction: .south, stopID: "S1", tripID: "\(route)\(min)",
                    headsign: "", time: at(min), lastStopID: last)
        }
        let s = snap([a("2", 1, last: "247"), a("3", 2, last: "257"), a("3", 3, last: "128"),
                      a("3", 4, last: "257"), a("3", 5, last: nil), a("3", 6, last: "ZZZ")])
        let rows = BoardBuilder.rows(snapshot: s, station: station, direction: nil, allowedRoutes: nil,
                                     size: .large, now: now, label: .lastStop, catalog: .bundled)
        #expect(rows.map(\.label) == ["Flatbush Av-Brooklyn College", "New Lots Av",
                                       "34 St-Penn Station", "Downtown"])
        #expect(rows.map(\.route) == ["2", "3", "3", "3"])
        #expect(rows[1].times == [at(2), at(4)])
        #expect(rows[3].times == [at(5), at(6)])
    }

    @Test func lastStopLabelLeavesPathHeadsign() {
        let path = Station(id: "p", name: "P", mode: .path, stopIDs: ["CHR"], routes: ["WTC"],
                           latitude: 0, longitude: 0, northLabel: "To NY", southLabel: "To NJ")
        let s = snap([arr("WTC", .north, 1, head: "World Trade Center")])
        let rows = BoardBuilder.rows(snapshot: s, station: path, direction: nil, allowedRoutes: nil,
                                     size: .large, now: now, label: .lastStop)
        #expect(rows.map(\.label) == ["World Trade Center"])
    }

    // MARK: Rail rows (R2)

    private static let railNow = ISO8601DateFormatter().date(from: "2026-11-21T18:08:27Z")!

    private func jamaicaSnapshot() throws -> (StationSnapshot, Station) {
        let st = try #require(StationCatalog.bundled.station(id: "lirr-102"))
        let a = try RailFeedParser.arrivals(from: fixture("lirr_gtfs.pb"), mode: .lirr,
                                            stopIDs: Set(st.stopIDs), now: Self.railNow)
        return (StationSnapshot(stationID: st.id, arrivals: a, alerts: [], fetchedAt: Self.railNow), st)
    }

    @Test func railRowsOneTrainPerRow() throws {
        let (s, st) = try jamaicaSnapshot()
        let rows = BoardBuilder.rows(snapshot: s, station: st, direction: nil, allowedRoutes: nil,
                                     size: .medium, now: Self.railNow)
        #expect(rows.count == 4)
        #expect(rows.map(\.label) == ["Ronkonkoma", "Penn Station", "West Hempstead", "Atlantic Terminal"])
        #expect(rows.allSatisfy { $0.times.count == 1 })
        #expect(rows.map(\.tracks) == [["8"], ["1"], ["7"], ["12"]])
    }

    @Test func railRowsIgnoreTrainLabelSetting() throws {
        let (s, st) = try jamaicaSnapshot()
        let a = BoardBuilder.rows(snapshot: s, station: st, direction: nil, allowedRoutes: nil,
                                  size: .medium, now: Self.railNow, label: .lastStop)
        let b = BoardBuilder.rows(snapshot: s, station: st, direction: nil, allowedRoutes: nil,
                                  size: .medium, now: Self.railNow, label: .direction)
        #expect(a == b)
    }

    @Test func railRowsFilterDirection() throws {
        let (s, st) = try jamaicaSnapshot()
        let rows = BoardBuilder.rows(snapshot: s, station: st, direction: .north, allowedRoutes: nil,
                                     size: .large, now: Self.railNow)
        #expect(!rows.isEmpty)
        #expect(rows.allSatisfy { $0.direction == .north })
    }

    @Test func trackedRailLine() throws {
        let (s, st) = try jamaicaSnapshot()
        let row = try #require(BoardBuilder.tracked(route: "RON", direction: .south, label: "Ronkonkoma",
                                                    snapshot: s, station: st, now: Self.railNow,
                                                    trainLabel: .direction))
        #expect(row.route == "RON")
        #expect(row.label == "Ronkonkoma")
        #expect(!row.times.isEmpty && row.times.count <= 3)
        #expect(row.times == row.times.sorted())
        #expect(row.tracks.count == row.times.count)
        let ron = s.arrivals.filter { $0.route == "RON" && $0.direction == .south }
        let toRonkonkoma = ron.filter { a in
            StationCatalog.bundled.stations.first { $0.mode == .lirr && $0.stopIDs.contains(a.lastStopID ?? "") }?.name
                == "Ronkonkoma"
        }
        #expect(row.times == Array(toRonkonkoma.map(\.time).sorted().prefix(3)))
    }

    @Test func trackedSubwayUnchanged() throws {
        let st = try #require(StationCatalog.bundled.station(id: "complex-441"))
        let a = try SubwayFeedParser.arrivals(from: fixture("nyct_gtfs.pb"), stopIDs: Set(st.stopIDs), now: now)
        let s = StationSnapshot(stationID: st.id, arrivals: a, alerts: [], fetchedAt: now)
        let grouped = try #require(BoardBuilder.rows(snapshot: s, station: st, direction: nil, allowedRoutes: nil,
                                                     size: .large, now: now)
            .first { $0.route == "2" && $0.direction == .south })
        let row = try #require(BoardBuilder.tracked(route: "2", direction: .south, label: grouped.label,
                                                    snapshot: s, station: st, now: now, trainLabel: .direction))
        #expect(row == grouped)
        #expect(row.tracks.isEmpty)
    }
}
