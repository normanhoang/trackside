import ActivityKit
import Foundation
import TransitCore

/// One tracked train line (route + direction) at one station.
struct TrainActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var times: [Date]      // next + 2 following
        var fetchedAt: Date
    }

    let stationID: String
    let stationName: String
    let route: String
    let direction: Direction
    let label: String
    let colorHex: String?
    /// Start + 30 min: the activity never outlives this.
    let deadline: Date
}
