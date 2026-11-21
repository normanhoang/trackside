import SwiftUI

struct WidgetSwatch: Identifiable, Hashable {
    let id: String          // stored in AppSettings.widgetColorID
    let name: String
    let hex: String
    let darkText: Bool      // light backgrounds need dark text

    var color: Color { Color(hex: hex) }
}

/// The widget background colors. Defined once; the app's Settings grid and the widgets both read it.
enum WidgetPalette {
    static let swatches: [WidgetSwatch] = [
        WidgetSwatch(id: "black", name: "Black", hex: "#000000", darkText: false),
        WidgetSwatch(id: "charcoal", name: "Charcoal", hex: "#1C1C1E", darkText: false),
        WidgetSwatch(id: "graphite", name: "Graphite", hex: "#3A3A3C", darkText: false),
        WidgetSwatch(id: "slate", name: "Slate", hex: "#2C3E50", darkText: false),
        WidgetSwatch(id: "navy", name: "Navy", hex: "#0B1F3A", darkText: false),
        WidgetSwatch(id: "midnight", name: "Midnight", hex: "#191970", darkText: false),
        WidgetSwatch(id: "blue", name: "Blue", hex: "#0039A6", darkText: false),
        WidgetSwatch(id: "sky", name: "Sky", hex: "#1E88E5", darkText: false),
        WidgetSwatch(id: "teal", name: "Teal", hex: "#00796B", darkText: false),
        WidgetSwatch(id: "green", name: "Green", hex: "#00933C", darkText: false),
        WidgetSwatch(id: "forest", name: "Forest", hex: "#1B5E20", darkText: false),
        WidgetSwatch(id: "lime", name: "Lime", hex: "#6CBE45", darkText: true),
        WidgetSwatch(id: "olive", name: "Olive", hex: "#556B2F", darkText: false),
        WidgetSwatch(id: "yellow", name: "Yellow", hex: "#FCCC0A", darkText: true),
        WidgetSwatch(id: "amber", name: "Amber", hex: "#FFB300", darkText: true),
        WidgetSwatch(id: "orange", name: "Orange", hex: "#FF6319", darkText: false),
        WidgetSwatch(id: "red", name: "Red", hex: "#EE352E", darkText: false),
        WidgetSwatch(id: "crimson", name: "Crimson", hex: "#B71C1C", darkText: false),
        WidgetSwatch(id: "pink", name: "Pink", hex: "#D81B60", darkText: false),
        WidgetSwatch(id: "purple", name: "Purple", hex: "#B933AD", darkText: false),
        WidgetSwatch(id: "violet", name: "Violet", hex: "#5E35B1", darkText: false),
        WidgetSwatch(id: "brown", name: "Brown", hex: "#996633", darkText: false),
        WidgetSwatch(id: "gray", name: "Gray", hex: "#808183", darkText: false),
        WidgetSwatch(id: "white", name: "White", hex: "#FFFFFF", darkText: true),
    ]

    /// The swatch for an ID; unknown IDs fall back to black (the default).
    static subscript(id: String) -> WidgetSwatch {
        swatches.first { $0.id == id } ?? swatches[0]
    }
}
