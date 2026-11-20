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
    }

    /// Arrivals per requested station code. A code missing from the JSON has no key ("no data").
    public static func arrivals(from data: Data, stationCodes: Set<String>, fetchedAt: Date) throws -> [String: [Arrival]] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        var out: [String: [Arrival]] = [:]
        for station in response.results where stationCodes.contains(station.consideredStation) {
            let code = station.consideredStation
            out[code] = out[code] ?? []   // present but empty => "No trains"; absent => no data
            for dest in station.destinations {
                let direction: Direction = dest.label == "ToNY" ? .north : .south
                for m in dest.messages {
                    guard let seconds = Int(m.secondsToArrival) else { continue }
                    out[code, default: []].append(Arrival(
                        route: m.target,
                        direction: direction,
                        stopID: code,
                        tripID: "\(code)-\(m.target)-\(dest.label)-\(seconds)",
                        headsign: m.headSign,
                        time: fetchedAt.addingTimeInterval(TimeInterval(seconds)),
                        colorHex: m.lineColor))
                }
            }
            out[code, default: []].sort { $0.time < $1.time }
        }
        return out
    }
}
