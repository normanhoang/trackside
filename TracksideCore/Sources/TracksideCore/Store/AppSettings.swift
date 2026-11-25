import Foundation

public enum AppColor: String, Codable, Sendable, CaseIterable { case system, dark, light }

public struct AppSettings: Codable, Hashable, Sendable {
    public var favoritesRadiusMeters: Double = 243.84        // 800 ft; clamp 200 ft ... 1 mi
    public var appColor: AppColor = .system
    public var widgetColorID: String = "black"
    public var showPlaceIcons: Bool = true
    public var showAlerts: Bool = true
    public var vacationMode: Bool = true
    public var enabledModes: Set<Mode> = Set(Mode.allCases)  // Systems; never empty
    public var autoModes: Set<Mode> = [.subway, .path]       // Auto widgets include, as chosen (may include disabled)

    /// Auto include ∩ Systems; every enabled system when that is empty.
    public var effectiveAutoModes: Set<Mode> {
        let both = autoModes.intersection(enabledModes)
        return both.isEmpty ? enabledModes : both
    }

    /// The Nearby/Search filter's systems: the one picked, or for All (nil) every system on in Systems.
    /// A picked system that has since been turned off falls back to All.
    public func filterModes(_ filter: Mode?) -> Set<Mode> {
        if let filter, enabledModes.contains(filter) { return [filter] }
        return enabledModes
    }

    public static let vacationThresholdMeters: Double = 3218.688   // 2 mi
    static let minRadiusMeters: Double = 60.96
    static let maxRadiusMeters: Double = 1609.344

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case favoritesRadiusMeters, appColor, widgetColorID, showPlaceIcons, showAlerts, vacationMode
        case enabledModes, autoModes
    }

    /// Every key is optional; a missing or unreadable value keeps that field's default.
    /// Keys of removed settings (trainLabel, timeFormat, tabs, …) are ignored.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        favoritesRadiusMeters = min(Self.maxRadiusMeters,
                                    max(Self.minRadiusMeters, value(.favoritesRadiusMeters, favoritesRadiusMeters)))
        appColor = value(.appColor, appColor)
        widgetColorID = value(.widgetColorID, widgetColorID)
        showPlaceIcons = value(.showPlaceIcons, showPlaceIcons)
        showAlerts = value(.showAlerts, showAlerts)
        vacationMode = value(.vacationMode, vacationMode)
        let decodedModes: Set<Mode> = value(.enabledModes, [])
        enabledModes = decodedModes.isEmpty ? Set(Mode.allCases) : decodedModes
        autoModes = value(.autoModes, autoModes)
    }
}
