import Foundation

/// LIRR branches and Metro-North lines: GTFS route_id → short code + official color
/// (from each railroad's static routes.txt). Codes namespace railroad routes so LIRR's
/// route "1" never reads as the subway's 1 train. Keep in sync with scripts/build_rail_stations.py.
public enum RailLines {
    private static let lirr: [String: (code: String, colorHex: String)] = [
        "1": ("BAB", "#00985F"), "2": ("HEM", "#CE8E00"), "3": ("OB", "#00AF3F"),
        "4": ("RON", "#A626AA"), "5": ("MTK", "#00B2A9"), "6": ("LB", "#FF6319"),
        "7": ("FR", "#6E3219"), "8": ("WH", "#00A1DE"), "9": ("PW", "#C60C30"),
        "10": ("PJ", "#006EC7"), "11": ("BP", "#60269E"), "12": ("CTZ", "#4D5357"),
        "13": ("GP", "#A626AA"),
    ]
    private static let mnr: [String: (code: String, colorHex: String)] = [
        "1": ("HUD", "#009B3A"), "2": ("HAR", "#0039A6"), "3": ("NH", "#EE0034"),
        "4": ("NC", "#EE0034"), "5": ("DAN", "#EE0034"), "6": ("WAT", "#EE0034"),
    ]

    private static func table(_ mode: Mode) -> [String: (code: String, colorHex: String)] {
        switch mode {
        case .lirr: lirr
        case .mnr: mnr
        case .subway, .path: [:]
        }
    }

    public static func line(mode: Mode, routeID: String) -> (code: String, colorHex: String)? {
        table(mode)[routeID]
    }

    /// A branch code's color within one railroad (e.g. station header badges); nil when unknown.
    public static func colorHex(mode: Mode, code: String) -> String? {
        table(mode).values.first { $0.code == code }?.colorHex
    }

    /// route_id → code, for translating alert route IDs.
    public static func routeMap(for mode: Mode) -> [String: String] {
        table(mode).mapValues(\.code)
    }
}
