import ActivityKit
import SwiftUI
import WidgetKit
import TransitCore

struct TrainLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrainActivityAttributes.self) { context in
            TrainActivityView(context: context)
                .padding(16)
                .foregroundStyle(.white)
                .activityBackgroundTint(Color.black.opacity(0.8))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    TrainActivityView(context: context)
                }
            } compactLeading: {
                RouteBadge(route: context.attributes.route, colorHex: context.attributes.colorHex, size: 20)
            } compactTrailing: {
                Countdown(context: context)
                    .frame(maxWidth: 48)
            } minimal: {
                RouteBadge(route: context.attributes.route, colorHex: context.attributes.colorHex, size: 20)
            }
        }
    }
}

/// Lock screen card and expanded Dynamic Island: badge + big countdown, "then 8:51 PM, 8:56 PM · Downtown",
/// station name and "as of". Stale (10 min after the fetch, or the train time passed) → `--`.
private struct TrainActivityView: View {
    let context: ActivityViewContext<TrainActivityAttributes>

    var body: some View {
        let a = context.attributes
        HStack(alignment: .center, spacing: 12) {
            RouteBadge(route: a.route, colorHex: a.colorHex, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Countdown(context: context)
                    .font(.system(size: 34, weight: .bold))
                Text(following).font(.subheadline).lineLimit(1)
                HStack {
                    Text(a.stationName).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("as of " + USFormat.clock(context.state.fetchedAt))
                }
                .font(.caption)
                .opacity(0.7)
            }
        }
    }

    /// Clock times, not minutes: the card isn't redrawn while the phone is locked, so a
    /// minute count would go wrong. Only the big countdown ticks.
    private var following: String {
        let label = context.attributes.label
        guard !context.isStale else { return label }
        let rest = context.state.times.dropFirst().map { USFormat.clock($0) }
        return rest.isEmpty ? label : "then " + rest.joined(separator: ", ") + " · " + label
    }
}

/// Counts down to the tracked train every second, or `--` once stale.
private struct Countdown: View {
    let context: ActivityViewContext<TrainActivityAttributes>

    var body: some View {
        if !context.isStale, let next = context.state.times.first {
            let from = min(context.state.fetchedAt, next)
            Text(timerInterval: from...next, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else {
            Text("--")
        }
    }
}
