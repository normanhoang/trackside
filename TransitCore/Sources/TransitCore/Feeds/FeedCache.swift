import Foundation

/// Shares one download per URL for a short time, including requests already in flight, so
/// refreshing several railroad stations fetches each railroad's feed once. Failures aren't kept.
actor FeedCache {
    private let ttl: TimeInterval
    private var entries: [URL: (task: Task<Data, Error>, at: Date)] = [:]

    init(ttl: TimeInterval = 20) { self.ttl = ttl }

    func data(from url: URL, fetcher: HTTPFetching, now: Date) async throws -> Data {
        if let entry = entries[url], abs(now.timeIntervalSince(entry.at)) < ttl {
            return try await entry.task.value
        }
        let task = Task { try await fetcher.data(from: url) }
        entries[url] = (task, now)
        do {
            return try await task.value
        } catch {
            if entries[url]?.task == task { entries[url] = nil }
            throw error
        }
    }
}
