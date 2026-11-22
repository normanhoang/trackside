import SwiftUI

/// A route bullet in the official MTA colors. `colorHex` (e.g. a PATH lineColor) overrides the table.
struct RouteBadge: View {
    let route: String
    let colorHex: String?
    var size: CGFloat = 22

    private static let colors: [String: String] = {
        let groups: [(hex: String, routes: [String])] = [
            ("#EE352E", ["1", "2", "3"]),
            ("#00933C", ["4", "5", "6"]),
            ("#B933AD", ["7"]),
            ("#0039A6", ["A", "C", "E", "SI", "SIR"]),
            ("#FF6319", ["B", "D", "F", "M"]),
            ("#6CBE45", ["G"]),
            ("#996633", ["J", "Z"]),
            ("#A7A9AC", ["L"]),
            ("#FCCC0A", ["N", "Q", "R", "W"]),
            ("#808183", ["S", "GS", "FS", "H"]),
        ]
        var map: [String: String] = [:]
        for g in groups { for r in g.routes { map[r] = g.hex } }
        return map
    }()

    private static let blackText: Set<String> = ["N", "Q", "R", "W"]

    /// Shuttles read "S" and Staten Island reads "SIR", as on MTA signage.
    private var text: String {
        switch route {
        case "GS", "FS", "H": "S"
        case "SI": "SIR"
        default: route
        }
    }

    /// The color this route's badge is drawn in.
    static func hex(route: String, colorHex: String?) -> String {
        colorHex ?? colors[route] ?? "#808183"
    }

    private var background: Color {
        Color(hex: Self.hex(route: route, colorHex: colorHex))
    }

    var body: some View {
        let label = Text(text)
            .font(.system(size: size * 0.6, weight: .bold))
            .foregroundStyle(Self.blackText.contains(route) ? Color.black : Color.white)
            .lineLimit(1)
        if text.count <= 1 {
            label
                .frame(width: size, height: size)
                .background(background, in: Circle())
        } else {
            label
                .padding(.horizontal, size * 0.3)
                .frame(minWidth: size, minHeight: size)
                .background(background, in: Capsule())
        }
    }
}

extension Color {
    /// "#RRGGBB" or "RRGGBB". Anything unparsable is gray.
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard s.count == 6, let v = UInt32(s, radix: 16) else {
            self = .gray
            return
        }
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}
