import Foundation

public enum PathFeedParser {
    private struct Response: Decodable { let results: [Station] }
    private struct Station: Decodable {
        let consideredStation: String
        let destinations: [Destination]
    }
    private struct Destination: Decodable {
        let label: String
        let messages: [Message]
    }
    private struct Message: Decodable {
        let target: String
        let secondsToArrival: String
        let lineColor: String?
        let headSign: String
        let lastUpdated: String?
    }

    public struct Result: Sendable {
        /// Arrivals per requested station code. A code missing from the JSON has no key ("no data").
        public let arrivals: [String: [Arrival]]
        /// Per station code, the oldest parseable `lastUpdated` among the messages used.
        public let oldestUpdate: [String: Date]
    }

    /// Arrivals per requested station code. A code missing from the JSON has no key ("no data").
    public static func arrivals(from data: Data, stationCodes: Set<String>, fetchedAt: Date) throws -> [String: [Arrival]] {
        try parse(from: data, stationCodes: stationCodes, fetchedAt: fetchedAt).arrivals
    }

    /// Each countdown is measured from its message's `lastUpdated`, so arrival = lastUpdated + seconds.
    /// A message whose `lastUpdated` won't parse falls back to `fetchedAt`.
    public static func parse(from data: Data, stationCodes: Set<String>, fetchedAt: Date) throws -> Result {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let formatter = ISO8601DateFormatter()
        var out: [String: [Arrival]] = [:]
        var oldest: [String: Date] = [:]
        for station in response.results where stationCodes.contains(station.consideredStation) {
            let code = station.consideredStation
            out[code] = out[code] ?? []   // present but empty => "No trains"; absent => no data
            for dest in station.destinations {
                let direction: Direction = dest.label == "ToNY" ? .north : .south
                for m in dest.messages {
                    guard let seconds = Int(m.secondsToArrival) else { continue }
                    let updated = m.lastUpdated.flatMap { parseTimestamp($0, formatter) }
                    if let updated { oldest[code] = min(oldest[code] ?? updated, updated) }
                    out[code, default: []].append(Arrival(
                        route: m.target,
                        direction: direction,
                        stopID: code,
                        tripID: "\(code)-\(m.target)-\(dest.label)-\(seconds)",
                        headsign: m.headSign,
                        time: (updated ?? fetchedAt).addingTimeInterval(TimeInterval(seconds)),
                        colorHex: m.lineColor))
                }
            }
            out[code, default: []].sort { $0.time < $1.time }
        }
        return Result(arrivals: out, oldestUpdate: oldest)
    }

    /// ISO 8601 with any number of fractional digits, e.g. `2026-11-19T18:06:27.981959-05:00`.
    /// (`ISO8601DateFormatter` rejects 6 fractional digits.)
    public static func parseTimestamp(_ s: String) -> Date? {
        parseTimestamp(s, ISO8601DateFormatter())
    }

    private static func parseTimestamp(_ s: String, _ formatter: ISO8601DateFormatter) -> Date? {
        let chars = Array(s)
        guard chars.count >= 20 else { return nil }
        var i = 19
        var fraction = 0.0
        if chars[i] == "." {
            i += 1
            let start = i
            while i < chars.count, chars[i].isASCII, chars[i].isNumber { i += 1 }
            guard i > start, let f = Double("0." + String(chars[start..<i])) else { return nil }
            fraction = f
        }
        guard let whole = formatter.date(from: String(chars[0..<19]) + String(chars[i...])) else { return nil }
        return whole.addingTimeInterval(fraction)
    }
}
