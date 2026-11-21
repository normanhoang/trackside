import SwiftUI
import UIKit
import TransitCore

/// A station's live board. With no pinned direction and Station display = Separate,
/// it renders one card per direction.
struct StationCardView: View {
    let station: Station
    var direction: Direction? = nil
    var allowedRoutes: Set<String>? = nil
    var place: SavedPlace? = nil
    var meters: Double? = nil
    var onHeart: (() -> Void)? = nil

    @Environment(AppModel.self) private var model

    var body: some View {
        if direction == nil && model.settings.stationDisplay == .separate {
            VStack(spacing: 12) {
                card(direction: .north)
                card(direction: .south)
            }
        } else {
            card(direction: direction)
        }
    }

    private func card(direction: Direction?) -> some View {
        StationCard(station: station, direction: direction, allowedRoutes: allowedRoutes,
                    place: place, meters: meters, onHeart: onHeart)
    }
}

private struct StationCard: View {
    let station: Station
    let direction: Direction?
    let allowedRoutes: Set<String>?
    let place: SavedPlace?
    let meters: Double?
    let onHeart: (() -> Void)?

    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    private static let maxRows = 6

    var body: some View {
        let settings = model.settings
        let snapshot = model.snapshot(for: station)
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 10) {
                header
                if let snapshot {
                    let freshness = FreshnessPolicy.state(fetchedAt: snapshot.fetchedAt, now: now)
                    ForEach(rows(snapshot, now: now), id: \.self) { row in
                        let rowView = BoardRowView(row: row, freshness: freshness, now: now, settings: settings)
                        if row.times.isEmpty || freshness == .expired {
                            rowView
                        } else {
                            // Tap a row → "Track this" starts a Live Activity for that route + direction.
                            Menu {
                                Button(intent: TrackIntent(row: row, stationID: station.id)) {
                                    Label("Track this", systemImage: "bell.badge")
                                }
                            } label: {
                                rowView.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.primary)
                        }
                    }
                    if settings.showAlerts {
                        ForEach(alerts(snapshot), id: \.id) { alert in
                            Label(alert.header, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    Text(updatedText(snapshot, now: now, settings: settings))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Loading…").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                if let place {
                    Label(place.name, systemImage: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.pink)
                }
                Button(action: openMaps) {
                    HStack(spacing: 4) {
                        Text(station.name).font(.headline).foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        ForEach(badgeRoutes, id: \.self) { RouteBadge(route: $0, colorHex: nil, size: 18) }
                    }
                }
                .buttonStyle(.plain)
                .disabled(!model.settings.openMapsOnTap)
                if let direction {
                    Text(direction == .north ? station.northLabel : station.southLabel)
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(distanceText).font(.caption).foregroundStyle(.secondary)
            if let onHeart {
                Button(action: onHeart) { Image(systemName: "heart") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Save as a place")
            }
        }
    }

    /// PATH line keys are targets, not bullets, so only subway gets header badges.
    private var badgeRoutes: [String] {
        guard station.mode == .subway else { return [] }
        return station.routes.filter { allowedRoutes?.contains($0) ?? true }
    }

    private var distanceText: String {
        var parts: [String] = []
        if let meters { parts.append(USFormat.distance(meters: meters)) }
        if let eta = model.etas[station.id] { parts.append("\(max(1, Int((eta / 60).rounded(.up)))) min walk") }
        return parts.joined(separator: " · ")
    }

    private func rows(_ snapshot: StationSnapshot, now: Date) -> [BoardRow] {
        let label = model.settings.trainLabel
        func build(_ d: Direction?) -> [BoardRow] {
            BoardBuilder.rows(snapshot: snapshot, station: station, direction: d,
                              allowedRoutes: allowedRoutes, size: .large, now: now, label: label)
        }
        if direction != nil { return build(direction) }
        // Both directions: BoardBuilder caps .large at 4, so ask per direction and keep the soonest 6.
        let both = (build(.north) + build(.south))
            .filter { !$0.times.isEmpty }
            .sorted { $0.times[0] < $1.times[0] }
        return both.isEmpty ? build(nil) : Array(both.prefix(Self.maxRows))
    }

    private func alerts(_ snapshot: StationSnapshot) -> [ServiceAlert] {
        let routes = allowedRoutes ?? Set(station.routes)
        return snapshot.alerts.filter { !$0.routes.isDisjoint(with: routes) }
    }

    private func updatedText(_ snapshot: StationSnapshot, now: Date, settings: AppSettings) -> String {
        switch settings.updatedFormat {
        case .exact: "as of " + USFormat.updated(fetchedAt: snapshot.fetchedAt, now: now, format: .exact)
        case .relative: "Updated " + USFormat.updated(fetchedAt: snapshot.fetchedAt, now: now, format: .relative)
        }
    }

    private func openMaps() {
        let settings = model.settings
        guard settings.openMapsOnTap else { return }
        let coord = "\(station.latitude),\(station.longitude)"
        if settings.preferGoogleMaps,
           let google = URL(string: "comgooglemaps://?daddr=\(coord)&directionsmode=walking"),
           UIApplication.shared.canOpenURL(google) {
            openURL(google)
        } else if let apple = URL(string: "maps://?daddr=\(coord)&dirflg=w") {
            openURL(apple)
        }
    }
}

struct BoardRowView: View {
    let row: BoardRow
    let freshness: Freshness
    let now: Date
    let settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            if !row.route.isEmpty { RouteBadge(route: row.route, colorHex: row.colorHex) }
            Text(row.label).lineLimit(1)
            if row.hasAlert && settings.showAlerts {
                Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            }
            Spacer()
            times
        }
        .font(.body)
    }

    @ViewBuilder private var times: some View {
        if freshness == .expired {
            Text("--").foregroundStyle(.secondary)
        } else if !row.times.isEmpty {
            let strings = row.times.map { USFormat.trainTime($0, now: now, format: settings.timeFormat) }
            let rest = Text(strings.dropFirst().map { " · " + $0 }.joined()).foregroundStyle(.secondary)
            Text("\(Text(strings[0]).bold())\(rest)")
                .monospacedDigit()
                .opacity(freshness == .estimated ? 0.5 : 1)
        }
    }
}
