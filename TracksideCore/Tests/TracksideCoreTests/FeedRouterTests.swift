import Foundation
import Testing
@testable import TracksideCore

@Suite struct FeedRouterTests {
    private func feeds(_ routes: [String]) -> Set<URL> { FeedRouter.subwayFeeds(for: routes) }
    private func urls(_ suffixes: String...) -> Set<URL> {
        Set(suffixes.map { URL(string: FeedRouter.base + $0)! })
    }

    @Test func numberedLinesShareMainFeed() {
        #expect(feeds(["2", "3"]) == urls("nyct%2Fgtfs"))
    }
    @Test func aceFeed() {
        #expect(feeds(["A", "C", "E"]) == urls("nyct%2Fgtfs-ace"))
    }
    @Test func mixedMainAndNqrw() {
        #expect(feeds(["1", "2", "3", "7", "GS", "N", "Q", "R", "W"]) == urls("nyct%2Fgtfs", "nyct%2Fgtfs-nqrw"))
    }
    @Test func franklinAndRockawayShuttles() {
        #expect(feeds(["FS", "H"]) == urls("nyct%2Fgtfs-bdfm", "nyct%2Fgtfs-ace"))
    }
    @Test func statenIsland() {
        #expect(feeds(["SI"]) == urls("nyct%2Fgtfs-si"))
    }
    @Test func bdfm() {
        #expect(feeds(["B", "D", "F", "M"]) == urls("nyct%2Fgtfs-bdfm"))
    }
    @Test func singleFeeds() {
        #expect(feeds(["G"]) == urls("nyct%2Fgtfs-g"))
        #expect(feeds(["J", "Z"]) == urls("nyct%2Fgtfs-jz"))
        #expect(feeds(["L"]) == urls("nyct%2Fgtfs-l"))
    }
    @Test func unknownRouteIgnored() {
        #expect(feeds(["XYZ"]).isEmpty)
        #expect(feeds([]).isEmpty)
    }
    @Test func urlsKeepLiteralPercentEncoding() {
        #expect(feeds(["A"]).first?.absoluteString == "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/nyct%2Fgtfs-ace")
        #expect(FeedRouter.alertsURL.absoluteString == "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/camsys%2Fsubway-alerts.json")
        #expect(FeedRouter.pathURL.absoluteString == "https://www.panynj.gov/bin/portauthority/ridepath.json")
    }
}

@Suite struct RailFeedRouterTests {
    @Test func railFeedURLs() {
        #expect(FeedRouter.railFeed(for: .lirr) == URL(string: FeedRouter.base + "lirr%2Fgtfs-lirr"))
        #expect(FeedRouter.railFeed(for: .mnr) == URL(string: FeedRouter.base + "mnr%2Fgtfs-mnr"))
        #expect(FeedRouter.railFeed(for: .subway) == nil)
        #expect(FeedRouter.railAlerts(for: .lirr) == URL(string: FeedRouter.base + "camsys%2Flirr-alerts.json"))
        #expect(FeedRouter.railAlerts(for: .mnr) == URL(string: FeedRouter.base + "camsys%2Fmnr-alerts.json"))
        #expect(FeedRouter.railAlerts(for: .path) == nil)
    }
}
