import Foundation
import Testing
@testable import TracksideCore

private func decode(_ json: String) throws -> AppSettings {
    try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
}

@Suite struct AppSettingsTests {
    @Test func defaults() {
        let s = AppSettings()
        #expect(s.trainLabel == .direction)
        #expect(s.stationDisplay == .one)
        #expect(s.favoritesRadiusMeters == 243.84)
        #expect(s.appColor == .system)
        #expect(s.widgetColorID == "black")
        #expect(s.showPlaceIcons && s.showAlerts && s.vacationMode)
        #expect(s.timeFormat == .minutesWithM)
        #expect(s.updatedFormat == .relative)
        #expect(s.openMapsOnTap)
        #expect(!s.preferGoogleMaps)
        #expect(s.tabs == [.nearby, .saved, .search])
        #expect(AppSettings.vacationThresholdMeters == 3218.688)
    }

    @Test func emptyObjectDecodesToDefaults() throws {
        #expect(try decode("{}") == AppSettings())
    }

    @Test func partialObjectKeepsOtherDefaults() throws {
        var expected = AppSettings()
        expected.timeFormat = .clock
        #expect(try decode(#"{"timeFormat":"clock"}"#) == expected)
    }

    @Test func unknownEnumValueFallsBackToFieldDefault() throws {
        var expected = AppSettings()
        expected.updatedFormat = .exact
        #expect(try decode(#"{"timeFormat":"bogus","updatedFormat":"exact"}"#) == expected)
    }

    @Test func radiusIsClamped() throws {
        #expect(try decode(#"{"favoritesRadiusMeters":10}"#).favoritesRadiusMeters == 60.96)
        #expect(try decode(#"{"favoritesRadiusMeters":5000}"#).favoritesRadiusMeters == 1609.344)
    }

    @Test func emptyTabsDecodeToDefaultThree() throws {
        #expect(try decode(#"{"tabs":[]}"#).tabs == [.nearby, .saved, .search])
        #expect(try decode(#"{"tabs":["search","nearby"]}"#).tabs == [.search, .nearby])
    }

    @Test func sharedStoreRoundTripsSettings() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedStore(directory: dir)
        #expect(store.settings == AppSettings())
        var s = AppSettings()
        s.trainLabel = .lastStop
        s.tabs = [.saved]
        s.favoritesRadiusMeters = 500
        store.settings = s
        #expect(SharedStore(directory: dir).settings == s)
    }

    @Test func corruptSettingsFileYieldsDefaults() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedStore(directory: dir)
        try Data("not json{".utf8).write(to: dir.appendingPathComponent("settings.json"))
        #expect(store.settings == AppSettings())
    }

    // MARK: Systems / Auto include (R2)

    @Test func railSettingsDefaults() throws {
        let s = AppSettings()
        #expect(s.enabledModes == Set(Mode.allCases))
        #expect(s.autoModes == [.subway, .path])
        let old = try decode(#"{"trainLabel":"lastStop","vacationMode":false}"#)
        #expect(old.enabledModes == Set(Mode.allCases))
        #expect(old.autoModes == [.subway, .path])
    }

    @Test func emptyEnabledModesDecodesToAll() throws {
        let s = try decode(#"{"enabledModes":[]}"#)
        #expect(s.enabledModes == Set(Mode.allCases))
    }

    @Test func effectiveAutoFallsBackToEnabledSystems() {
        var s = AppSettings()
        s.enabledModes = [.lirr]
        s.autoModes = [.subway, .path]
        #expect(s.effectiveAutoModes == [.lirr])
    }

    @Test func greyedAutoModeKeepsValue() throws {
        var s = AppSettings()
        s.enabledModes = [.subway]
        s.autoModes = [.subway, .lirr]
        #expect(s.effectiveAutoModes == [.subway])
        let round = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(round.autoModes == [.subway, .lirr])
        #expect(round.enabledModes == [.subway])
    }
}
