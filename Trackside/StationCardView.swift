import SwiftUI
import UIKit
import TracksideCore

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
                        let rowView = BoardRowView(row: row, freshness: freshness, now: now, settings: settings,
                                                   isRail: station.mode.isRail)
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

    // The name has priority for width: the badges wrap under it first, then the distance moves
    // down, and only a name wider than the whole card wraps.
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let place {
                Label(place.name, systemImage: "heart.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.pink)
            }
            ViewThatFits(in: .horizontal) {
                if !station.mode.isRail {   // railroad pills always go under the name
                    HStack(alignment: .firstTextBaseline) {
                        mapsButton {
                            HStack(spacing: 4) {
                                nameText.fixedSize()
                                badges
                            }
                        }
                        Spacer(minLength: 0)
                        distance.fixedSize()
                        heartButton
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        mapsButton { nameText.fixedSize() }
                        Spacer(minLength: 0)
                        distance.fixedSize()
                        heartButton
                    }
                    wrappedBadges
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        mapsButton {
                            nameText
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        heartButton
                    }
                    wrappedBadges
                    distance
                }
            }
            if let direction {
                Text(direction == .north ? station.northLabel : station.southLabel)
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var nameText: some View {
        Text(station.name).font(.headline).foregroundStyle(.primary)
    }

    private var distance: some View {
        Text(distanceText).font(.caption).foregroundStyle(.secondary)
    }

    private func mapsButton(@ViewBuilder label: () -> some View) -> some View {
        Button(action: openMaps, label: label)
            .buttonStyle(.plain)
            .disabled(!model.settings.openMapsOnTap)
    }

    @ViewBuilder private var heartButton: some View {
        if let onHeart {
            Button(action: onHeart) { Image(systemName: "heart") }
                .buttonStyle(.borderless)
                .accessibilityLabel("Save as a place")
        }
    }

    @ViewBuilder private var wrappedBadges: some View {
        if !badgeRoutes.isEmpty {
            mapsButton { FlowLayout(spacing: 4) { badges } }
                // Ideal width 0: many badges must not stop ViewThatFits from keeping the name on one line.
                .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var badges: some View {
        GroupedBadges(routes: badgeRoutes, mode: station.mode)
    }

    /// PATH line keys are targets, not bullets, so PATH gets no header badges.
    private var badgeRoutes: [String] {
        guard station.mode != .path else { return [] }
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
    /// Rail rows are one train each: clock time + track, ignoring Time format.
    var isRail = false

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
        } else if isRail, let time = row.times.first {
            Text(USFormat.railTime(time, track: row.tracks.first ?? nil))
                .bold()
                .monospacedDigit()
                .opacity(freshness == .estimated ? 0.5 : 1)
        } else if !row.times.isEmpty {
            let strings = row.times.map { USFormat.trainTime($0, now: now, format: settings.timeFormat) }
            let rest = Text(strings.dropFirst().map { " · " + $0 }.joined()).foregroundStyle(.secondary)
            Text("\(Text(strings[0]).bold())\(rest)")
                .monospacedDigit()
                .opacity(freshness == .estimated ? 0.5 : 1)
        }
    }
}

/// Header and Search badges, one unbreakable HStack per color, so a FlowLayout wraps only between colors.
struct GroupedBadges: View {
    let routes: [String]
    let mode: Mode

    var body: some View {
        let groups = RouteGroups.byColor(routes) { RouteBadge.hex(route: $0, colorHex: hex($0)) }
        ForEach(groups, id: \.self) { group in
            HStack(spacing: 4) {
                ForEach(group, id: \.self) { RouteBadge(route: $0, colorHex: hex($0), size: 18) }
            }
        }
    }

    private func hex(_ route: String) -> String? { RailLines.colorHex(mode: mode, code: route) }
}

/// Left-aligned rows that wrap, for route badges.
struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if let last = rows.last, last.width + spacing + size.width <= width {
                rows[rows.count - 1] = (last.indices + [i], last.width + spacing + size.width, max(last.height, size.height))
            } else {
                rows.append(([i], size.width, size.height))
            }
        }
        return rows
    }
}
