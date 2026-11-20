import Foundation

/// Maps subway route IDs (GTFS-realtime route IDs) to the MTA feed endpoints that carry them.
public enum FeedRouter {
    public static let base = "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/"

    public static let pathURL = URL(string: "https://www.panynj.gov/bin/portauthority/ridepath.json")!
    public static let alertsURL = URL(string: base + "camsys%2Fsubway-alerts.json")!

    private static let feedByRoute: [String: String] = {
        let groups: [(feed: String, routes: [String])] = [
            ("nyct%2Fgtfs", ["1", "2", "3", "4", "5", "6", "7", "GS"]),
            ("nyct%2Fgtfs-ace", ["A", "C", "E", "H"]),
            ("nyct%2Fgtfs-bdfm", ["B", "D", "F", "M", "FS"]),
            ("nyct%2Fgtfs-g", ["G"]),
            ("nyct%2Fgtfs-jz", ["J", "Z"]),
            ("nyct%2Fgtfs-nqrw", ["N", "Q", "R", "W"]),
            ("nyct%2Fgtfs-l", ["L"]),
            ("nyct%2Fgtfs-si", ["SI"]),
        ]
        var map: [String: String] = [:]
        for g in groups { for r in g.routes { map[r] = g.feed } }
        return map
    }()

    /// Distinct feed URLs needed to cover `routes`. Unknown route IDs are ignored.
    public static func subwayFeeds(for routes: some Sequence<String>) -> Set<URL> {
        Set(routes.compactMap { feedByRoute[$0] }.compactMap { URL(string: base + $0) })
    }
}
