import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol HTTPFetching: Sendable {
    func data(from url: URL) async throws -> Data
}

public struct URLSessionFetcher: HTTPFetching {
    private let session: URLSession

    public init(timeout: TimeInterval = 8) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        self.session = URLSession(configuration: config)
    }

    public func data(from url: URL) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: url) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    continuation.resume(throwing: URLError(.badServerResponse))
                } else if let data {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                }
            }
            task.resume()
        }
    }
}

public struct TransitClient: Sendable {
    private let fetcher: HTTPFetching
    private let store: SharedStore
    private let now: @Sendable () -> Date
    /// Shared by copies of this client: one feed or alerts download serves every station.
    private let cache = FeedCache()

    public init(fetcher: HTTPFetching, store: SharedStore, now: @Sendable @escaping () -> Date = { Date() }) {
        self.fetcher = fetcher
        self.store = store
        self.now = now
    }

    /// Fetches fresh arrivals (and alerts for subway and railroads) and saves a snapshot.
    /// On any arrival failure, or PATH "no data", returns the stored snapshot untouched.
    public func refresh(_ station: Station) async -> StationSnapshot? {
        await refreshOutcome(station).snapshot
    }

    /// `refresh`, plus whether the fetch worked: `fetched` is false when `snapshot` is the stored one.
    public func refreshOutcome(_ station: Station) async -> (snapshot: StationSnapshot?, fetched: Bool) {
        let fetchedAt = now()
        do {
            let snapshot: StationSnapshot
            switch station.mode {
            case .subway: snapshot = try await subwaySnapshot(station, at: fetchedAt)
            case .path: snapshot = try await pathSnapshot(station, at: fetchedAt)
            case .lirr, .mnr: snapshot = try await railSnapshot(station, at: fetchedAt)
            }
            store.save(snapshot)
            return (snapshot, true)
        } catch {
            return (store.snapshot(stationID: station.id), false)
        }
    }

    private struct NoData: Error {}

    private func subwaySnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        let stopIDs = Set(station.stopIDs)
        let urls = Array(FeedRouter.subwayFeeds(for: station.routes))
        let fetcher = self.fetcher
        let cache = self.cache

        // Alerts start alongside the arrivals and are best-effort: a failure leaves arrivals intact.
        async let alertsData: Data? = try? cache.data(from: FeedRouter.alertsURL, fetcher: fetcher, now: fetchedAt)

        let feeds = try await withThrowingTaskGroup(of: (arrivals: [Arrival], timestamp: Date?).self) { group in
            for url in urls {
                group.addTask {
                    let data = try await cache.data(from: url, fetcher: fetcher, now: fetchedAt)
                    return try SubwayFeedParser.parse(from: data, stopIDs: stopIDs, now: fetchedAt)
                }
            }
            var all: [(arrivals: [Arrival], timestamp: Date?)] = []
            for try await feed in group { all.append(feed) }
            return all
        }

        let routes = Set(station.routes)
        var alerts: [ServiceAlert] = []
        if let data = await alertsData,
           let parsed = try? AlertsParser.activeUnplanned(from: data, now: fetchedAt) {
            alerts = parsed.filter { !$0.routes.isDisjoint(with: routes) }
        }

        return StationSnapshot(stationID: station.id, arrivals: SubwayFeedParser.merge(feeds.map(\.arrivals)),
                               alerts: alerts, fetchedAt: dataTime(feeds.map(\.timestamp), now: fetchedAt))
    }

    private func railSnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        guard let url = FeedRouter.railFeed(for: station.mode) else { throw NoData() }
        let data = try await cache.data(from: url, fetcher: fetcher, now: fetchedAt)
        let feed = try RailFeedParser.parse(from: data, mode: station.mode,
                                            stopIDs: Set(station.stopIDs), now: fetchedAt)

        // Alerts are best-effort: a failure leaves arrivals intact.
        let routes = Set(station.routes)
        var alerts: [ServiceAlert] = []
        if let alertsURL = FeedRouter.railAlerts(for: station.mode),
           let data = try? await cache.data(from: alertsURL, fetcher: fetcher, now: fetchedAt),
           let parsed = try? AlertsParser.activeUnplanned(from: data, now: fetchedAt,
                                                          routeMap: RailLines.routeMap(for: station.mode)) {
            alerts = parsed.filter { !$0.routes.isDisjoint(with: routes) }
        }
        return StationSnapshot(stationID: station.id, arrivals: feed.arrivals, alerts: alerts,
                               fetchedAt: dataTime([feed.timestamp], now: fetchedAt))
    }

    /// How old the data is: the oldest feed header, capped at now (now when no header has a time).
    private func dataTime(_ headers: [Date?], now: Date) -> Date {
        headers.compactMap { $0 }.min().map { min($0, now) } ?? now
    }

    private func pathSnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        let data = try await fetcher.data(from: FeedRouter.pathURL)
        let parsed = try PathFeedParser.parse(from: data, stationCodes: Set(station.stopIDs), fetchedAt: fetchedAt)
        let byStation = parsed.arrivals
        // A station absent from the JSON is "no data", not "no trains".
        let present = station.stopIDs.filter { byStation[$0] != nil }
        guard !present.isEmpty else { throw NoData() }
        let arrivals = present.flatMap { byStation[$0] ?? [] }.sorted { $0.time < $1.time }
        // Freshness measures how old the data is: the oldest `lastUpdated` used, capped at now.
        let dataTime = present.compactMap { parsed.oldestUpdate[$0] }.min().map { min($0, fetchedAt) } ?? fetchedAt
        return StationSnapshot(stationID: station.id, arrivals: arrivals, alerts: [], fetchedAt: dataTime)
    }
}
