import CoreLocation
import SwiftUI
import WidgetKit
import TracksideCore

/// One SharedStore per widget process: its lock is per instance.
enum WatchWidgetStore {
    static let shared: SharedStore = SharedStore.appGroup() ?? SharedStore(
        directory: URL.applicationSupportDirectory.appendingPathComponent("TransitStore"))
}

@main
struct TracksideWatchWidgets: WidgetBundle {
    var body: some Widget { TracksideWatchWidget() }
}

/// Smart Stack (rectangular) and round complication (circular): plain Auto, the phone's Auto widget rule.
struct TracksideWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TracksideWatchWidget", provider: WatchProvider()) { entry in
            WatchWidgetView(entry: entry)
        }
        .configurationDisplayName("Trackside")
        .description("Next trains at the nearest station.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

struct WatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> TransitEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (TransitEntry) -> Void) {
        // Previews aren't what's on the face: no log line (the phone logs timelines only too).
        Task { completion(await Self.load(family: nil).entries.first ?? .placeholder) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TransitEntry>) -> Void) {
        Task {
            let loaded = await Self.load(family: context.family.logName)
            completion(Timeline(entries: loaded.entries, policy: .after(loaded.reload)))
        }
    }

    /// The app's load path, with the app's location rules (W14): no usable fix, or access denied/restricted,
    /// gives the no-location entry without calling the loader (whose stored-fix fallback is the phone's).
    /// (watchOS has no `isAuthorizedForWidgetUpdates`.) A non-nil `family` writes one Widget Activity line.
    private static func load(family: String?) async -> (entries: [TransitEntry], reload: Date) {
        let store = WatchWidgetStore.shared
        let manager = CLLocationManager()
        let now = Date()
        let denied = manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted
        let cached = manager.location.map {
            CodableLocation(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude, at: $0.timestamp)
        }
        let stored = store.lastKnownLocation
        guard let location = WatchWidgetLocation.pick(denied: denied, stored: stored,
                                                      cached: cached, now: now) else {
            if let family {
                store.appendWidgetLog(WidgetLogEntry(
                    at: now, family: family, station: nil, path: .noStation, snapshotAge: nil, fetchSeconds: nil,
                    location: WatchWidgetLocation.noLocationNote(denied: denied, stored: stored,
                                                                 cached: cached, places: store.savedPlaces, now: now)))
            }
            return WatchWidgetLocation.noLocation(settings: store.settings, now: now)
        }
        return await WidgetLoader.load(source: .auto(mode: nil), recordAutoShown: false,
                                       log: family.map {
                                           logger(family: $0, store: store, at: now,
                                                  fromWidget: WatchWidgetLocation.usesCached(stored: stored, cached: cached))
                                       } ?? { _, _, _, _, _ in },
                                       store: store, client: TransitClient(fetcher: URLSessionFetcher(), store: store),
                                       location: location, accuracy: nil)
    }

    /// One Widget Activity line per load, like the phone's `WidgetLoader.logger(family:)`.
    /// `fromWidget`: whether the fix used was Core Location's cached one (false = the stored fix).
    private static func logger(family: String, store: SharedStore, at: Date, fromWidget: Bool) -> WidgetLoader.Log {
        { station, path, snapshot, fetchSeconds, location in
            store.appendWidgetLog(WidgetLogEntry(
                at: at, family: family, station: station?.name, path: path,
                snapshotAge: snapshot.map { Date().timeIntervalSince($0.fetchedAt) },
                fetchSeconds: fetchSeconds, location: WatchWidgetLocation.relabel(location, fromWidget: fromWidget)))
        }
    }
}

extension WidgetFamily {
    /// Widget Activity's family name (the phone's names for the same families).
    var logName: String {
        switch self {
        case .accessoryRectangular: "rectangular"
        case .accessoryCircular: "circular"
        default: String(describing: self)
        }
    }
}

struct WatchWidgetView: View {
    let entry: TransitEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: CircularView(entry: entry)
            default: RectangularView(entry: entry)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

/// Station name + distance, then the next 2 rows.
private struct RectangularView: View {
    let entry: TransitEntry

    var body: some View {
        if let board = entry.board {
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text(board.station.name).font(.headline).lineLimit(1)
                    Spacer(minLength: 2)
                    if let meters = board.meters {
                        Text(USFormat.distance(meters: meters)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                if let rows = entry.rows(size: .rectangular) {
                    ForEach(rows, id: \.self) { row in
                        WidgetRow(row: row, entry: entry)
                    }
                } else {
                    Text("--").font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(entry.message).font(.caption).multilineTextAlignment(.leading)
        }
    }
}

/// Badge, direction, then the next time bold and the one after (widget freshness rule, R21):
/// "≈" and half opacity when estimated or clock only, "--" when expired. Subway/PATH: "4m · 9m", or
/// "≈8:51 · 8:57" clock times from 10 to 30 min. Rail (one train): "8:51 PM · Trk 4" at every
/// freshness, as on the phone.
private struct WidgetRow: View {
    let row: BoardRow
    let entry: TransitEntry

    var body: some View {
        HStack(spacing: 3) {
            if row.route.isEmpty {
                Text(row.label).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                RouteBadge(route: row.route, colorHex: row.colorHex, size: 14)
                Text(row.label).lineLimit(1)
                Spacer(minLength: 2)
                times.layoutPriority(1)
            }
        }
        .font(.caption)
    }

    private var times: some View {
        let mark = entry.freshness.isApproximate ? "≈" : ""
        let texts: [String] = row.times.prefix(entry.isRail ? 1 : 2).map { time in
            if entry.freshness == .expired { return "--" }
            if entry.isRail { return USFormat.railTime(time, track: row.tracks.first ?? nil) }
            return entry.freshness == .clockOnly ? USFormat.shortClock(time) : USFormat.trainTime(time, now: entry.date)
        }
        let first = texts.first.map { mark + $0 } ?? "--"
        let rest = texts.dropFirst().map { " · " + $0 }.joined()
        return Text("\(Text(first).bold())\(Text(rest).foregroundStyle(.secondary))")
            .monospacedDigit()
            .lineLimit(1)
            .opacity(entry.freshness.isApproximate ? 0.5 : 1)
    }
}

/// Route badge + `WatchFormat.circular` ("4m", rail "8:51", "≈" when stale, "--" when expired).
private struct CircularView: View {
    let entry: TransitEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let row = entry.rows(size: .circular)?.first, !row.route.isEmpty {
                VStack(spacing: 1) {
                    RouteBadge(route: row.route, colorHex: row.colorHex, size: 16)
                    Text(WatchFormat.circular(row, isRail: entry.isRail, freshness: entry.freshness, now: entry.date))
                        .font(.system(size: 12, weight: .bold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            } else {
                // No time to show (no fresh location, vacation, or expired data): show the app's
                // train glyph instead of "--", so the slot reads as Trackside and a tap opens it.
                Image("TracksideGlyph")
                    .resizable()
                    .scaledToFit()
                    .padding(9)
                    .widgetAccentable()
                    .accessibilityLabel("Trackside")
            }
        }
    }
}
