import Foundation
import Testing
@testable import TracksideCore

private func decode(_ json: String) throws -> AppSettings {
    try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
}

@Suite struct AppSettingsTests {
    @Test func defaults() {
        let s = AppSettings()
        #expect(s.favoritesRadiusMeters == 243.84)
        #expect(s.appColor == .system)
        #expect(s.widgetColorID == "black")
        #expect(s.showPlaceIcons && s.showAlerts && s.vacationMode)
        #expect(AppSettings.vacationThresholdMeters == 3218.688)
    }

    @Test func emptyObjectDecodesToDefaults() throws {
        #expect(try decode("{}") == AppSettings())
    }

    @Test func partialObjectKeepsOtherDefaults() throws {
        var expected = AppSettings()
        expected.widgetColorID = "pink"
        #expect(try decode(#"{"widgetColorID":"pink"}"#) == expected)
    }

    @Test func unknownEnumValueFallsBackToFieldDefault() throws {
        var expected = AppSettings()
        expected.widgetColorID = "pink"
        #expect(try decode(#"{"appColor":"bogus","widgetColorID":"pink"}"#) == expected)
    }

    @Test func radiusIsClamped() throws {
        #expect(try decode(#"{"favoritesRadiusMeters":10}"#).favoritesRadiusMeters == 60.96)
        #expect(try decode(#"{"favoritesRadiusMeters":5000}"#).favoritesRadiusMeters == 1609.344)
    }

    @Test func removedKeysAreIgnored() throws {
        let json = #"{"trainLabel":"lastStop","stationDisplay":"separate","timeFormat":"clock","updatedFormat":"exact","openMapsOnTap":false,"preferGoogleMaps":true,"tabs":["search"],"widgetColorID":"pink"}"#
        var expected = AppSettings()
        expected.widgetColorID = "pink"
        #expect(try decode(json) == expected)
    }

    @Test func sharedStoreRoundTripsSettings() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SharedStore(directory: dir)
        #expect(store.settings == AppSettings())
        var s = AppSettings()
        s.appColor = .dark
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

    // MARK: Nearby/Search filter

    @Test func allFilterShowsEverySystemThatIsOn() {
        var s = AppSettings()
        s.autoModes = [.subway, .path]          // Auto widgets include doesn't narrow "All"
        #expect(s.filterModes(nil) == Set(Mode.allCases))
        s.enabledModes = [.subway, .path]
        #expect(s.filterModes(nil) == [.subway, .path])
    }

    @Test func pickedFilterShowsOneSystemThatIsOn() {
        var s = AppSettings()
        #expect(s.filterModes(.mnr) == [.mnr])
        s.enabledModes = [.subway]
        #expect(s.filterModes(.mnr) == [.subway])   // a system that was turned off falls back to All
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
