import Foundation
import Testing
@testable import TracksideCore

private let catalog = StationCatalog.bundled
private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

private func makeStore() -> SharedStore {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return SharedStore(directory: dir)
}

// ~0.00180 deg latitude ≈ 200 m
private let homeLat = 40.7995, homeLon = -73.9516
private func loc(dLat: Double = 0, dLon: Double = 0) -> CodableLocation {
    CodableLocation(latitude: homeLat + dLat, longitude: homeLon + dLon, at: t0)
}
private func home(radius: Double = 241.4, hidden: Set<String> = []) -> SavedPlace {
    SavedPlace(name: "Home", latitude: homeLat, longitude: homeLon, radiusMeters: radius,
               stationID: "complex-441", direction: .south, hiddenRoutes: hidden)
}
private func board(_ r: Resolution) -> ResolvedBoard? {
    if case .board(let b) = r { return b }
    return nil
}

@Test func insideRadiusUsesSavedPlaceSouthOnly() throws {
    let store = makeStore()
    let h = home(hidden: ["3"])
    store.savedPlaces = [h]
    let b = try #require(board(SourceResolver.resolve(.auto(mode: nil), location: loc(dLat: 0.0018),
                                                      store: store, catalog: catalog)))
    #expect(b.place?.id == h.id)
    #expect(b.station.id == "complex-441")
    #expect(b.direction == .south)
    let station = try #require(catalog.station(id: "complex-441"))
    #expect(b.allowedRoutes == Set(station.routes).subtracting(["3"]))
    #expect(abs(try #require(b.meters) - 200) < 5)
    #expect(store.lastUsedPlaceID == h.id)
}

@Test func outsideRadiusUsesNearestStationBothDirections() throws {
    let store = makeStore()
    store.savedPlaces = [home()]
    let l = loc(dLat: 0.0027)  // ~300 m
    let b = try #require(board(SourceResolver.resolve(.auto(mode: nil), location: l,
                                                      store: store, catalog: catalog)))
    let expected = try #require(catalog.nearest(latitude: l.latitude, longitude: l.longitude,
                                                mode: nil, limit: 1).first)
    #expect(b.station.id == expected.station.id)
    #expect(b.direction == nil)
    #expect(b.allowedRoutes == nil)
    #expect(b.place == nil)
    #expect(store.lastUsedPlaceID == nil)
}

@Test func overlappingPlacesPickEarlierInList() throws {
    let store = makeStore()
    let far = SavedPlace(name: "Far", latitude: homeLat + 0.0010, longitude: homeLon, radiusMeters: 500,
                         stationID: "complex-441", direction: .north)
    let near = SavedPlace(name: "Near", latitude: homeLat - 0.0005, longitude: homeLon, radiusMeters: 500,
                          stationID: "complex-441", direction: .south)
    store.savedPlaces = [far, near]
    let b = try #require(board(SourceResolver.resolve(.auto(mode: nil), location: loc(),
                                                      store: store, catalog: catalog)))
    #expect(b.place?.id == far.id)   // list order wins, not nearest center
}

@Test func autoPathModeNearSubwayStationReturnsPathStation() throws {
    let store = makeStore()
    let b = try #require(board(SourceResolver.resolve(.auto(mode: .path), location: loc(),
                                                      store: store, catalog: catalog)))
    let expected = try #require(catalog.nearest(latitude: homeLat, longitude: homeLon,
                                                mode: .path, limit: 1).first)
    #expect(b.station.id == expected.station.id)
}

@Test func modeFilterSkipsContainingPlaceOfOtherMode() throws {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    let l = loc(dLat: 0.0018)
    let path = try #require(board(SourceResolver.resolve(.auto(mode: .path), location: l,
                                                         store: store, catalog: catalog)))
    let expected = try #require(catalog.nearest(latitude: l.latitude, longitude: l.longitude,
                                                mode: .path, limit: 1).first)
    #expect(path.station.id == expected.station.id)
    #expect(path.place == nil)
    for m in [Mode.subway, nil] {
        let b = try #require(board(SourceResolver.resolve(.auto(mode: m), location: l,
                                                          store: store, catalog: catalog)))
        #expect(b.place?.id == h.id)
    }
}

@Test func modeFilterSkipsLastUsedPlaceOfOtherMode() {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    store.lastUsedPlaceID = h.id
    #expect(board(SourceResolver.resolve(.auto(mode: .path), location: nil, store: store, catalog: catalog)) == nil)
    #expect(board(SourceResolver.resolve(.auto(mode: .subway), location: nil, store: store, catalog: catalog))?.place?.id == h.id)
}

@Test func savedPlaceWithDeletedIDNeedsSetup() {
    let store = makeStore()
    store.savedPlaces = [home()]
    let r = SourceResolver.resolve(.savedPlace(UUID()), location: nil, store: store, catalog: catalog)
    #expect(board(r) == nil)
}

@Test func savedPlaceResolvesWithoutLocation() throws {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(h.id), location: nil,
                                                      store: store, catalog: catalog)))
    #expect(b.place?.id == h.id)
    #expect(b.direction == .south)
    #expect(b.meters == nil)
}

@Test func autoWithNoLocationAndNoHistoryNeedsSetup() {
    let r = SourceResolver.resolve(.auto(mode: nil), location: nil, store: makeStore(), catalog: catalog)
    #expect(board(r) == nil)
}

@Test func autoNoLocationFallsBackToLastKnownLocation() throws {
    let store = makeStore()
    store.lastKnownLocation = loc()
    let b = try #require(board(SourceResolver.resolve(.auto(mode: nil), location: nil,
                                                      store: store, catalog: catalog)))
    #expect(b.station.mode == .subway)
    #expect(b.place == nil)
}

@Test func autoNoLocationFallsBackToLastUsedPlace() throws {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    store.lastUsedPlaceID = h.id
    let b = try #require(board(SourceResolver.resolve(.auto(mode: nil), location: nil,
                                                      store: store, catalog: catalog)))
    #expect(b.place?.id == h.id)
    #expect(b.direction == .south)
}

@Test func lastUsedPlaceThatWasDeletedNeedsSetup() {
    let store = makeStore()
    store.lastUsedPlaceID = UUID()
    let r = SourceResolver.resolve(.auto(mode: nil), location: nil, store: store, catalog: catalog)
    #expect(board(r) == nil)
}

private func resolve(_ l: CodableLocation?, _ store: SharedStore, _ settings: AppSettings = AppSettings(),
                     source: WidgetSource = .auto(mode: nil)) -> Resolution {
    SourceResolver.resolve(source, location: l, store: store, catalog: catalog, settings: settings)
}

@Test func globalRadiusReplacesPerPlaceRadius() {
    let store = makeStore()
    // per-place radius 5 m would exclude a 200 m offset; the global 243.84 m includes it
    let h = home(radius: 5)
    store.savedPlaces = [h]
    #expect(board(resolve(loc(dLat: 0.0018), store))?.place?.id == h.id)
}

@Test func smallGlobalRadiusExcludesPlace() {
    let store = makeStore()
    store.savedPlaces = [home(radius: 5000)]
    var s = AppSettings()
    s.favoritesRadiusMeters = 60.96
    #expect(board(resolve(loc(dLat: 0.0009), store, s))?.place == nil)   // ~100 m
}

private let farAway = CodableLocation(latitude: 40.0, longitude: -75.5, at: t0)

@Test func farFromEverythingWithVacationModeReturnsVacationWithFirstPlace() throws {
    let store = makeStore()
    let first = home()
    let second = SavedPlace(name: "Work", latitude: 40.75, longitude: -73.99, stationID: "complex-611", direction: .north)
    store.savedPlaces = [first, second]
    guard case .vacation(let fallback) = resolve(farAway, store) else { Issue.record("expected vacation"); return }
    #expect(try #require(fallback).place?.id == first.id)
}

@Test func vacationWithNoPlacesHasNilFallback() {
    guard case .vacation(let fallback) = resolve(farAway, makeStore()) else { Issue.record("expected vacation"); return }
    #expect(fallback == nil)
}

@Test func vacationModeOffReturnsFarStation() {
    var s = AppSettings()
    s.vacationMode = false
    let b = board(resolve(farAway, makeStore(), s))
    #expect(b != nil)
    #expect(b!.meters! > AppSettings.vacationThresholdMeters)
}

@Test func savedPlaceSourceNeverVacation() {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    #expect(board(resolve(farAway, store, source: .savedPlace(h.id))) != nil)
}

@Test func harlemAutoPathReturnsPathBoardNotVacation() throws {
    let l = CodableLocation(latitude: 40.8075, longitude: -73.9465, at: t0)
    let b = try #require(board(resolve(l, makeStore(), source: .auto(mode: .path))))
    let expected = try #require(catalog.nearest(latitude: l.latitude, longitude: l.longitude,
                                                mode: .path, limit: 1).first)
    #expect(b.station.mode == .path)
    #expect(b.station.id == expected.station.id)
}

@Test func catskillsAutoPathIsVacation() {
    let l = CodableLocation(latitude: 42.10, longitude: -74.20, at: t0)
    guard case .vacation = resolve(l, makeStore(), source: .auto(mode: .path)) else {
        Issue.record("expected vacation"); return
    }
}

// MARK: Systems and Auto include (R2)

private let pennLIRR = CodableLocation(latitude: 40.75058844, longitude: -73.99358408, at: t0)
private let jamaica = CodableLocation(latitude: 40.699608, longitude: -73.80853, at: t0)
private let stamford = CodableLocation(latitude: 41.046611, longitude: -73.542846, at: t0)
private func jamaicaPlace() -> SavedPlace {
    SavedPlace(name: "Jamaica", latitude: jamaica.latitude, longitude: jamaica.longitude,
               stationID: "lirr-102", direction: .north)
}

@Test func autoIgnoresRailByDefault() throws {
    let b = try #require(board(resolve(pennLIRR, makeStore())))
    #expect(b.station.mode == .subway)
}

@Test func autoIncludesRailWhenOn() throws {
    var s = AppSettings()
    s.autoModes = [.subway, .path, .lirr]
    let b = try #require(board(resolve(pennLIRR, makeStore(), s)))
    #expect(b.station.id == "lirr-237")
}

@Test func autoSubwayWithSubwayOffIsSystemOff() {
    var s = AppSettings()
    s.enabledModes = [.path, .lirr, .mnr]
    guard case .systemOff(let m) = resolve(pennLIRR, makeStore(), s, source: .auto(mode: .subway)) else {
        Issue.record("expected systemOff"); return
    }
    #expect(m == .subway)
}

@Test func autoLIRRWorksWithLIRROutOfAutoInclude() throws {
    // Default settings: LIRR is off in "Auto widgets include"; the per-widget choice still narrows to it.
    let b = try #require(board(resolve(pennLIRR, makeStore(), AppSettings(), source: .auto(mode: .lirr))))
    #expect(b.station.mode == .lirr)
    #expect(b.station.id == "lirr-237")
}

@Test func autoMetroNorthIsNotVacationNearItsStation() throws {
    // R17: vacation distance for .auto(mode: m) includes m, so Stamford isn't "far from transit".
    let b = try #require(board(resolve(stamford, makeStore(), AppSettings(), source: .auto(mode: .mnr))))
    #expect(b.station.id == "mnr-124")
}

@Test func savedRailPlaceWinsWithRailOutOfAuto() throws {
    let store = makeStore()
    store.savedPlaces = [jamaicaPlace()]
    let b = try #require(board(resolve(jamaica, store)))
    #expect(b.station.id == "lirr-102")
}

/// Nearby "All" shows a saved Metro-North place while Auto include is only Subway + PATH (R26).
@Test func savedMetroNorthPlaceWinsWithRailOutOfAuto() throws {
    let store = makeStore()
    store.savedPlaces = [SavedPlace(name: "Stamford", latitude: stamford.latitude, longitude: stamford.longitude,
                                    stationID: "mnr-124")]
    let b = try #require(board(resolve(stamford, store)))
    #expect(b.station.id == "mnr-124")
    #expect(b.place?.name == "Stamford")
}

@Test func savedPlaceOfDisabledSystemDoesNotWinAuto() throws {
    let store = makeStore()
    store.savedPlaces = [jamaicaPlace()]
    var s = AppSettings()
    s.enabledModes = [.subway, .path, .mnr]
    let b = try #require(board(resolve(jamaica, store, s)))
    #expect(b.station.mode == .subway)
    #expect(b.place == nil)
}

@Test func vacationUsesAutoSystems() throws {
    guard case .vacation = resolve(stamford, makeStore()) else { Issue.record("expected vacation"); return }
    var s = AppSettings()
    s.autoModes = [.subway, .path, .mnr]
    let b = try #require(board(resolve(stamford, makeStore(), s)))
    #expect(b.station.id == "mnr-124")
}

// MARK: One-way stations

@Test func savedPlaceAtTerminalUsesTheDepartingDirection() throws {
    // Saved before the editor knew Flatbush Av only departs north ("Last Stop" was pickable).
    let store = makeStore()
    let p = SavedPlace(name: "Flatbush", latitude: 40.6328, longitude: -73.9475,
                       stationID: "complex-359", direction: .south)
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .north)
    #expect(b.allowedRoutes == ["2", "5"])
    #expect(b.routesByDirection == [.north: ["2", "5"]])
}

@Test func pathSavedPlaceHidesOnlyHiddenRoutes() throws {
    // PATH directions come from the feed's ToNY/ToNJ label, so routes aren't narrowed by direction.
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.7334, longitude: -74.0071,
                       stationID: "path-CHR", direction: .north, hiddenRoutes: ["HOB"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.allowedRoutes == ["33S", "JSQ"])
    #expect(b.routesByDirection == [.north: ["33S", "JSQ"]])
}

@Test func pathSavedPlaceKeepsTrainsTheFeedLabelsItsWay() throws {
    // Unverified: a night/weekend Hoboken train at Grove St may arrive labelled ToNY. Don't filter it out.
    let store = makeStore()
    let p = SavedPlace(name: "Grove", latitude: 40.7196, longitude: -74.0431,
                       stationID: "path-GRV", direction: .north)
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.allowedRoutes?.contains("HOB") == true)
    #expect(b.routesByDirection?[.north]?.contains("HOB") == true)
}

@Test func savedPlaceNeverHidesEveryRouteOfItsDirection() throws {
    // Hidden while the place pointed To NJ, then switched To NY: the board still shows To NY trains.
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.7334, longitude: -74.0071,
                       stationID: "path-CHR", direction: .north, hiddenRoutes: ["33S"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.allowedRoutes?.contains("33S") == true)
    #expect(b.routesByDirection?[.north]?.contains("33S") == true)
}

// MARK: Both directions

@Test func bothDirectionPlaceShowsBothWithNoLabel() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.8, longitude: -73.95, stationID: "complex-441")
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == nil)
    #expect(b.routesByDirection == [.north: ["2", "3"], .south: ["2", "3"]])
    #expect(b.allowedRoutes == ["2", "3"])
}

@Test func perDirectionHiddenRoutesApplyOnlyToTheirDirection() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Work", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["3"], hiddenSouth: [])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection == [.north: ["2"], .south: ["2", "3"]])
}

@Test func bothDirectionPlaceAtTerminalKeepsTheDepartingOne() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Flatbush", latitude: 40.6328, longitude: -73.9475, stationID: "complex-359")
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .north)
    #expect(b.routesByDirection == [.north: ["2", "5"]])
}

@Test func onDirectionWithEveryRouteHiddenIsDropped() throws {
    let store = makeStore()
    let p = SavedPlace(name: "X", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["2", "3"], hiddenSouth: ["3"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .south)
    #expect(b.routesByDirection == [.south: ["2"]])
}

@Test func everyRouteHiddenFallsBackToAllDeparting() throws {
    let store = makeStore()
    let p = SavedPlace(name: "X", latitude: 40.8, longitude: -73.95, stationID: "complex-441",
                       hiddenNorth: ["2", "3"], hiddenSouth: ["2", "3"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection == [.north: ["2", "3"], .south: ["2", "3"]])
}

@Test func pathBothDirectionsHidesOnlyPerDirection() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Grove", latitude: 40.7196, longitude: -74.0431, stationID: "path-GRV",
                       hiddenSouth: ["HOB"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.routesByDirection?[.north]?.contains("HOB") == true)
    #expect(b.routesByDirection?[.south]?.contains("HOB") == false)
}

@Test func oldLastStopPlaceBoardKeepsHiddenRoutes() throws {
    let store = makeStore()
    let p = SavedPlace(name: "Flatbush", latitude: 40.6328, longitude: -73.9475,
                       stationID: "complex-359", direction: .south, hiddenRoutes: ["5"])
    store.savedPlaces = [p]
    let b = try #require(board(SourceResolver.resolve(.savedPlace(p.id), location: nil, store: store, catalog: catalog)))
    #expect(b.direction == .north)
    #expect(b.routesByDirection == [.north: ["2"]])
}

// MARK: - Auto (2nd closest)

private func autoStations(_ l: CodableLocation, limit: Int) -> [Station] {
    catalog.nearest(latitude: l.latitude, longitude: l.longitude,
                    modes: AppSettings().effectiveAutoModes, limit: limit).map(\.station)
}

@Test func secondWithNoPlacesSkipsSameTrains() throws {
    let l = loc()
    let b = try #require(board(resolve(l, makeStore(), source: .autoSecond)))
    #expect(b.station.id == "complex-155")   // 2nd nearest is complex-440, 2/3 like Auto's
    #expect(b.place == nil)
}

@Test func secondSkipsInRangePlaceStation() throws {
    let store = makeStore()
    store.savedPlaces = [home()]
    let l = loc(dLat: 0.0018)
    #expect(board(resolve(l, store))?.station.id == "complex-441")
    let b = try #require(board(resolve(l, store, source: .autoSecond)))
    // Nearest station with a train complex-441 (2/3) doesn't have.
    let expected = try #require(autoStations(l, limit: 10).first { !Set($0.routes).isSubset(of: ["2", "3"]) })
    #expect(b.station.id == expected.id)
    #expect(b.place == nil)
}

/// Saved places only affect plain Auto: a second in-range place doesn't win 2nd closest.
@Test func secondIgnoresOtherInRangePlaces() throws {
    let store = makeStore()
    let other = try #require(autoStations(loc(), limit: 5).first { $0.id != "complex-441" })
    let h = home()
    let p2 = SavedPlace(name: "Work", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                        stationID: other.id, direction: .north)
    store.savedPlaces = [h, p2]
    #expect(board(resolve(loc(), store))?.place?.id == h.id)
    let b = try #require(board(resolve(loc(), store, source: .autoSecond)))
    #expect(b.place == nil)
    #expect(b.station.id == "complex-155")   // Work's station complex-440 is 2/3 like Home's
}

@Test func secondCountsSameStationPlacesOnce() throws {
    let store = makeStore()
    let a = home()
    let b2 = SavedPlace(name: "Home 2", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                        stationID: "complex-441", direction: .north)
    store.savedPlaces = [a, b2]
    let b = try #require(board(resolve(loc(), store, source: .autoSecond)))
    #expect(b.station.id != "complex-441")
    #expect(b.place == nil)
}

@Test func secondSkipsPlaceWithDisabledSystem() throws {
    let store = makeStore()
    let pathStation = try #require(catalog.nearest(latitude: homeLat, longitude: homeLon,
                                                   mode: .path, limit: 1).first?.station)
    let p = SavedPlace(name: "PATH", latitude: homeLat, longitude: homeLon, radiusMeters: 241.4,
                       stationID: pathStation.id, direction: .north)
    store.savedPlaces = [home(), p]
    var s = AppSettings()
    s.enabledModes.remove(.path)
    let b = try #require(board(resolve(loc(), store, s, source: .autoSecond)))
    #expect(b.place?.id != p.id)
    #expect(b.station.mode != .path)
}

@Test func secondDoesNotWriteLastUsedPlace() {
    let store = makeStore()
    store.savedPlaces = [home(), SavedPlace(name: "Home 2", latitude: homeLat, longitude: homeLon,
                                            radiusMeters: 241.4, stationID: "complex-441", direction: .north)]
    _ = resolve(loc(), store, source: .autoSecond)
    #expect(store.lastUsedPlaceID == nil)
}

@Test func secondWithNoLocationIgnoresLastUsedPlace() {
    let store = makeStore()
    let h = home()
    store.savedPlaces = [h]
    store.lastUsedPlaceID = h.id
    guard case .needsSetup = resolve(nil, store, source: .autoSecond) else {
        Issue.record("expected needsSetup"); return
    }
}

@Test func secondUsesLastKnownLocation() throws {
    let store = makeStore()
    store.lastKnownLocation = loc()
    let b = try #require(board(resolve(nil, store, source: .autoSecond)))
    #expect(b.station.id == "complex-155")
}

@Test func secondFollowsAutoIntoVacation() {
    guard case .vacation = resolve(farAway, makeStore(), source: .autoSecond) else {
        Issue.record("expected vacation"); return
    }
}

/// Auto shows an in-range rail place far from subway/PATH, so it isn't in vacation; neither is 2nd closest.
@Test func secondSkipsVacationWhenAutoShowsPlace() throws {
    let store = makeStore()
    store.savedPlaces = [SavedPlace(name: "Stamford", latitude: stamford.latitude, longitude: stamford.longitude,
                                    stationID: "mnr-124")]
    #expect(board(resolve(stamford, store))?.station.id == "mnr-124")
    let b = try #require(board(resolve(stamford, store, source: .autoSecond)))
    #expect(b.station.id != "mnr-124")
    #expect(b.place == nil)
}

// MARK: - Auto (2nd closest) skips the station Auto last showed

@Test func autoShownRoundTrips() {
    let store = makeStore()
    #expect(store.autoShown == nil)
    let v = AutoShown(stationID: "complex-441", at: t0)
    store.autoShown = v
    #expect(store.autoShown == v)
}

@Test func secondSkipsFreshAutoShown() throws {
    let store = makeStore()
    let l = loc()
    let near = autoStations(l, limit: 3)
    store.autoShown = AutoShown(stationID: near[1].id, at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: l, store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0.addingTimeInterval(3600))
    #expect(board(r)?.station.id == near[2].id)
}

@Test func secondIgnoresStaleAutoShown() throws {
    // Fresh, complex-155 would be skipped and its B/C count as Auto's (secondExcludesAutoShownStationsTrains).
    let store = makeStore()
    store.autoShown = AutoShown(stationID: "complex-155", at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: loc(), store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0.addingTimeInterval(3601))
    #expect(board(r)?.station.id == "complex-155")
}

/// Steady state: Auto is up to date and recorded its own pick; 2nd closest is unchanged by it.
@Test func secondWithAutoShownEqualToAutoPickIsUnchanged() throws {
    let store = makeStore()
    let l = loc()
    let near = autoStations(l, limit: 2)
    store.autoShown = AutoShown(stationID: near[0].id, at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: l, store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0)
    #expect(near[0].id == "complex-441")
    #expect(board(r)?.station.id == "complex-155")
}

// MARK: - Vacation: 2nd closest falls back to the 2nd saved place

@Test func secondVacationFallsBackToSecondPlace() throws {
    let store = makeStore()
    let first = home()
    let second = SavedPlace(name: "Work", latitude: 40.75, longitude: -73.99, stationID: "complex-611", direction: .north)
    store.savedPlaces = [first, second]
    guard case .vacation(let fallback) = resolve(farAway, store, source: .autoSecond) else {
        Issue.record("expected vacation"); return
    }
    #expect(try #require(fallback).place?.id == second.id)
}

@Test func secondVacationWithOnePlaceHasNilFallback() {
    let store = makeStore()
    store.savedPlaces = [home()]
    guard case .vacation(let fallback) = resolve(farAway, store, source: .autoSecond) else {
        Issue.record("expected vacation"); return
    }
    #expect(fallback == nil)
}

@Test func secondVacationSkipsPlaceOnAutosFallbackStation() throws {
    let store = makeStore()
    let first = home()
    let sameStation = SavedPlace(name: "Home 2", latitude: homeLat, longitude: homeLon,
                                 stationID: "complex-441", direction: .north)
    let work = SavedPlace(name: "Work", latitude: 40.75, longitude: -73.99, stationID: "complex-611", direction: .north)
    store.savedPlaces = [first, sameStation, work]
    guard case .vacation(let fallback) = resolve(farAway, store, source: .autoSecond) else {
        Issue.record("expected vacation"); return
    }
    #expect(try #require(fallback).place?.id == work.id)
}

// MARK: - Auto (2nd closest) prefers a station with different trains

@Test func secondAtHomeSkipsSameTrainsStation() throws {
    let b = try #require(board(resolve(loc(), makeStore(), source: .autoSecond)))
    #expect(b.station.id == "complex-155")   // not complex-440 (2/3 again)
}

@Test func secondAcceptsPartialOverlap() throws {
    let s = try #require(catalog.station(id: "complex-89"))
    let l = CodableLocation(latitude: s.latitude, longitude: s.longitude, at: t0)
    #expect(board(resolve(l, makeStore(), source: .autoSecond))?.station.id == "complex-88")  // J/Z adds Z
}

@Test func secondExcludesAutoShownStationsTrains() throws {
    // Auto last showed Cathedral Pkwy B/C: B/C now count as Auto's, so 116 St B/C is skipped too.
    let store = makeStore()
    store.autoShown = AutoShown(stationID: "complex-155", at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: loc(), store: store, catalog: catalog,
                                   settings: AppSettings(), now: t0)
    let id = try #require(board(r)?.station.id)
    #expect(!["complex-440", "complex-155", "complex-154"].contains(id))
    let routes = Set(try #require(catalog.station(id: id)).routes)
    #expect(!routes.subtracting(["2", "3", "B", "C"]).isEmpty)
}

@Test func secondCountsHiddenRoutesAsAutos() throws {
    let store = makeStore()
    store.savedPlaces = [home(hidden: ["3"])]
    #expect(board(resolve(loc(), store, source: .autoSecond))?.station.id == "complex-155")
}

@Test func secondFallsBackWhenNoStationAddsTrains() throws {
    var s = AppSettings()
    s.autoModes = [.mnr]; s.enabledModes.insert(.mnr)
    let gc = try #require(catalog.station(id: "mnr-1"))
    let l = CodableLocation(latitude: gc.latitude, longitude: gc.longitude, at: t0)
    let near = catalog.nearest(latitude: l.latitude, longitude: l.longitude, modes: [.mnr], limit: 2).map(\.station)
    #expect(near[0].id == "mnr-1")
    #expect(board(resolve(l, makeStore(), s, source: .autoSecond))?.station.id == near[1].id)
}

/// Fallback path with a fresh autoShown on the 2nd nearest: still a station, the 3rd nearest.
@Test func secondFallbackSkipsFreshAutoShown() throws {
    var s = AppSettings()
    s.autoModes = [.mnr]; s.enabledModes.insert(.mnr)
    let gc = try #require(catalog.station(id: "mnr-1"))
    let l = CodableLocation(latitude: gc.latitude, longitude: gc.longitude, at: t0)
    let near = catalog.nearest(latitude: l.latitude, longitude: l.longitude, modes: [.mnr], limit: 3).map(\.station)
    let store = makeStore()
    store.autoShown = AutoShown(stationID: near[1].id, at: t0)
    let r = SourceResolver.resolve(.autoSecond, location: l, store: store, catalog: catalog, settings: s, now: t0)
    #expect(board(r)?.station.id == near[2].id)
}
