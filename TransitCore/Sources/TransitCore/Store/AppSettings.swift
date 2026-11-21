import Foundation

public enum TrainLabel: String, Codable, Sendable, CaseIterable { case direction, lastStop }
public enum StationDisplay: String, Codable, Sendable, CaseIterable { case one, separate }
public enum AppColor: String, Codable, Sendable, CaseIterable { case system, dark, light }
public enum TimeFormat: String, Codable, Sendable, CaseIterable { case minutesWithM, numberOnly, clock }
public enum UpdatedFormat: String, Codable, Sendable, CaseIterable { case relative, exact }
public enum AppTab: String, Codable, Sendable, CaseIterable { case nearby, saved, search }

public struct AppSettings: Codable, Hashable, Sendable {
    public var trainLabel: TrainLabel = .direction
    public var stationDisplay: StationDisplay = .one
    public var favoritesRadiusMeters: Double = 243.84        // 800 ft; clamp 200 ft ... 1 mi
    public var appColor: AppColor = .system
    public var widgetColorID: String = "black"
    public var showPlaceIcons: Bool = true
    public var showAlerts: Bool = true
    public var vacationMode: Bool = true
    public var timeFormat: TimeFormat = .minutesWithM
    public var updatedFormat: UpdatedFormat = .relative
    public var openMapsOnTap: Bool = true
    public var preferGoogleMaps: Bool = false
    public var tabs: [AppTab] = AppSettings.defaultTabs      // order = display order; absent = hidden; never empty
    public var enabledModes: Set<Mode> = Set(Mode.allCases)  // Systems; never empty
    public var autoModes: Set<Mode> = [.subway, .path]       // Auto widgets include, as chosen (may include disabled)

    /// Auto include ∩ Systems; every enabled system when that is empty.
    public var effectiveAutoModes: Set<Mode> {
        let both = autoModes.intersection(enabledModes)
        return both.isEmpty ? enabledModes : both
    }

    public static let vacationThresholdMeters: Double = 3218.688   // 2 mi
    static let minRadiusMeters: Double = 60.96
    static let maxRadiusMeters: Double = 1609.344
    private static let defaultTabs: [AppTab] = [.nearby, .saved, .search]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case trainLabel, stationDisplay, favoritesRadiusMeters, appColor, widgetColorID, showPlaceIcons
        case showAlerts, vacationMode, timeFormat, updatedFormat, openMapsOnTap, preferGoogleMaps, tabs
        case enabledModes, autoModes
    }

    /// Every key is optional; a missing or unreadable value keeps that field's default.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        trainLabel = value(.trainLabel, trainLabel)
        stationDisplay = value(.stationDisplay, stationDisplay)
        favoritesRadiusMeters = min(Self.maxRadiusMeters,
                                    max(Self.minRadiusMeters, value(.favoritesRadiusMeters, favoritesRadiusMeters)))
        appColor = value(.appColor, appColor)
        widgetColorID = value(.widgetColorID, widgetColorID)
        showPlaceIcons = value(.showPlaceIcons, showPlaceIcons)
        showAlerts = value(.showAlerts, showAlerts)
        vacationMode = value(.vacationMode, vacationMode)
        timeFormat = value(.timeFormat, timeFormat)
        updatedFormat = value(.updatedFormat, updatedFormat)
        openMapsOnTap = value(.openMapsOnTap, openMapsOnTap)
        preferGoogleMaps = value(.preferGoogleMaps, preferGoogleMaps)
        let decodedTabs: [AppTab] = value(.tabs, [])
        tabs = decodedTabs.isEmpty ? Self.defaultTabs : decodedTabs
        let decodedModes: Set<Mode> = value(.enabledModes, [])
        enabledModes = decodedModes.isEmpty ? Set(Mode.allCases) : decodedModes
        autoModes = value(.autoModes, autoModes)
    }
}
