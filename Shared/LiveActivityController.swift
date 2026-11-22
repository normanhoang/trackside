import ActivityKit
import Foundation
import TracksideCore

/// Starts, updates and ends "Track this" Live Activities. There is no push server, so updates
/// only happen when the app (or a refresh intent) gets time to run.
///
/// ActivityKit has no scheduled end, and `end(dismissalPolicy: .after(_:))` ends the activity
/// at once (no Dynamic Island, no more updates). So the activity stays active, its `staleDate`
/// is the end time at the latest (the card shows `--` from then), and it is ended for real the
/// next time any of this code runs after that time.
enum LiveActivityController {
    static let maxDuration: TimeInterval = 1800
    static let staleAfter: TimeInterval = 600

    enum StartError: Error { case disabled, noTrains }

    static func start(row: BoardRow, station: Station, snapshot: StationSnapshot) throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw StartError.disabled }
        guard !row.times.isEmpty else { throw StartError.noTrains }
        let now = Date()
        // One activity per route + direction: a second Track replaces the first.
        for old in Activity<TrainActivityAttributes>.activities
        where old.attributes.route == row.route && old.attributes.direction == row.direction {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
        }
        let attributes = TrainActivityAttributes(
            stationID: station.id, stationName: station.name, route: row.route,
            direction: row.direction, label: row.label, colorHex: row.colorHex,
            isRail: station.mode.isRail, deadline: now.addingTimeInterval(maxDuration))
        let state = TrainActivityAttributes.ContentState(times: row.times, fetchedAt: snapshot.fetchedAt,
                                                         tracks: row.tracks)
        _ = try Activity.request(attributes: attributes, content: content(state, deadline: attributes.deadline))
    }

    /// Recomputes the tracked line's times from a fresh snapshot of its station.
    static func update(with snapshot: StationSnapshot) async {
        await endFinished()
        let now = Date()
        let settings = SharedStore.appGroup()?.settings ?? AppSettings()
        for activity in Activity<TrainActivityAttributes>.activities
        where activity.attributes.stationID == snapshot.stationID {
            let a = activity.attributes
            guard let station = StationCatalog.bundled.station(id: a.stationID) else { continue }
            // No upcoming trains in the new data: keep the last good times rather than blank the card.
            guard let row = BoardBuilder.tracked(route: a.route, direction: a.direction, label: a.label,
                                                 snapshot: snapshot, station: station, now: now,
                                                 trainLabel: settings.trainLabel),
                  !row.times.isEmpty else { continue }
            let state = TrainActivityAttributes.ContentState(times: row.times, fetchedAt: snapshot.fetchedAt,
                                                             tracks: row.tracks)
            await activity.update(content(state, deadline: a.deadline))
        }
    }

    /// Ends every activity whose tracked train time or 30-min deadline has passed.
    static func endFinished() async {
        let now = Date()
        for activity in Activity<TrainActivityAttributes>.activities
        where endDate(activity.content.state, deadline: activity.attributes.deadline) <= now {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func endDate(_ state: TrainActivityAttributes.ContentState, deadline: Date) -> Date {
        min(state.times.first ?? deadline, deadline)
    }

    private static func content(_ state: TrainActivityAttributes.ContentState,
                                deadline: Date) -> ActivityContent<TrainActivityAttributes.ContentState> {
        let stale = min(state.fetchedAt.addingTimeInterval(staleAfter), endDate(state, deadline: deadline))
        return ActivityContent(state: state, staleDate: stale)
    }
}
