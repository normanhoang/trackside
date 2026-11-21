import ActivityKit
import Foundation
import TransitCore

/// One tracked train line (route + direction) at one station.
struct TrainActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var times: [Date]      // next + 2 following
        var fetchedAt: Date
        var tracks: [String?] = []   // railroads: parallel to `times`; subway/PATH: []

        init(times: [Date], fetchedAt: Date, tracks: [String?] = []) {
            self.times = times
            self.fetchedAt = fetchedAt
            self.tracks = tracks
        }

        /// State saved before railroads has no `tracks`: decode it as [].
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            times = try c.decode([Date].self, forKey: .times)
            fetchedAt = try c.decode(Date.self, forKey: .fetchedAt)
            tracks = try c.decodeIfPresent([String?].self, forKey: .tracks) ?? []
        }
    }

    let stationID: String
    let stationName: String
    let route: String
    let direction: Direction
    let label: String
    let colorHex: String?
    /// LIRR / Metro-North: clock time + track instead of a countdown.
    let isRail: Bool
    /// Start + 30 min: the activity never outlives this.
    let deadline: Date
}
