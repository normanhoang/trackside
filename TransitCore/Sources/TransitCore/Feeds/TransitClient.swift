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
    /// Shared by copies of this client: one railroad feed download serves every station.
    private let cache = FeedCache()

    public init(fetcher: HTTPFetching, store: SharedStore, now: @Sendable @escaping () -> Date = { Date() }) {
        self.fetcher = fetcher
        self.store = store
        self.now = now
    }

    /// Fetches fresh arrivals (and alerts for subway and railroads) and saves a snapshot.
    /// On any arrival failure, or PATH "no data", returns the stored snapshot untouched.
    public func refresh(_ station: Station) async -> StationSnapshot? {
        let fetchedAt = now()
        do {
            let snapshot: StationSnapshot
            switch station.mode {
            case .subway: snapshot = try await subwaySnapshot(station, at: fetchedAt)
            case .path: snapshot = try await pathSnapshot(station, at: fetchedAt)
            case .lirr, .mnr: snapshot = try await railSnapshot(station, at: fetchedAt)
            }
            store.save(snapshot)
            return snapshot
        } catch {
            return store.snapshot(stationID: station.id)
        }
    }

    private struct NoData: Error {}

    private func subwaySnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        let stopIDs = Set(station.stopIDs)
        let urls = Array(FeedRouter.subwayFeeds(for: station.routes))
        let fetcher = self.fetcher

        let lists = try await withThrowingTaskGroup(of: [Arrival].self) { group in
            for url in urls {
                group.addTask {
                    let data = try await fetcher.data(from: url)
                    return try SubwayFeedParser.arrivals(from: data, stopIDs: stopIDs, now: fetchedAt)
                }
            }
            var all: [[Arrival]] = []
            for try await list in group { all.append(list) }
            return all
        }

        // Alerts are best-effort: a failure leaves arrivals intact.
        let routes = Set(station.routes)
        var alerts: [ServiceAlert] = []
        if let data = try? await fetcher.data(from: FeedRouter.alertsURL),
           let parsed = try? AlertsParser.activeUnplanned(from: data, now: fetchedAt) {
            alerts = parsed.filter { !$0.routes.isDisjoint(with: routes) }
        }

        return StationSnapshot(stationID: station.id, arrivals: SubwayFeedParser.merge(lists),
                               alerts: alerts, fetchedAt: fetchedAt)
    }

    private func railSnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        guard let url = FeedRouter.railFeed(for: station.mode) else { throw NoData() }
        let data = try await cache.data(from: url, fetcher: fetcher, now: fetchedAt)
        let arrivals = try RailFeedParser.arrivals(from: data, mode: station.mode,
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
        return StationSnapshot(stationID: station.id, arrivals: arrivals, alerts: alerts, fetchedAt: fetchedAt)
    }

    private func pathSnapshot(_ station: Station, at fetchedAt: Date) async throws -> StationSnapshot {
        let data = try await fetcher.data(from: FeedRouter.pathURL)
        let byStation = try PathFeedParser.arrivals(from: data, stationCodes: Set(station.stopIDs), fetchedAt: fetchedAt)
        // A station absent from the JSON is "no data", not "no trains".
        let present = station.stopIDs.filter { byStation[$0] != nil }
        guard !present.isEmpty else { throw NoData() }
        let arrivals = present.flatMap { byStation[$0] ?? [] }.sorted { $0.time < $1.time }
        return StationSnapshot(stationID: station.id, arrivals: arrivals, alerts: [], fetchedAt: fetchedAt)
    }
}
