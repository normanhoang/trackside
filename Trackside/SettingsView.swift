import SwiftUI
import TracksideCore

/// Every row of the spec's Settings table. Edits write SharedStore.settings and reload widgets (AppModel).
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// "200 ft" … "1 mi": the core clamps only on decode, so the slider holds the range.
    private static let radiusRange: ClosedRange<Double> = 60.96...1609.344

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Systems") {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        let on = model.settings.enabledModes.contains(mode)
                        Toggle(mode.displayName, isOn: Binding(
                            get: { model.settings.enabledModes.contains(mode) },
                            set: { if $0 { model.settings.enabledModes.insert(mode) }
                                   else if model.settings.enabledModes.count > 1 { model.settings.enabledModes.remove(mode) } }))
                            .disabled(on && model.settings.enabledModes.count == 1)   // one system stays on
                    }
                }
                Section {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        Toggle(mode.displayName, isOn: Binding(
                            get: { model.settings.autoModes.contains(mode) },
                            set: { if $0 { model.settings.autoModes.insert(mode) } else { model.settings.autoModes.remove(mode) } }))
                            .disabled(!model.settings.enabledModes.contains(mode))   // greyed, keeps its value
                    }
                } header: {
                    Text("Auto widgets include")
                } footer: {
                    let none = model.settings.autoModes.isDisjoint(with: model.settings.enabledModes)
                    Text("Auto widgets near Penn Station or Grand Central keep showing the subway unless LIRR / Metro-North are on here."
                         + (none ? "\n\nNothing selected here is turned on, so Auto uses every system that's on." : ""))
                }
                Section("App color") {
                    ChoiceCards(options: AppColor.allCases, selection: $model.settings.appColor) { option in
                        switch option {
                        case .system: ("System", AnyView(colorPreview(.white, .black)))
                        case .dark: ("Dark", AnyView(colorPreview(.black, .black)))
                        case .light: ("Light", AnyView(colorPreview(.white, .white)))
                        }
                    }
                }
                Section("Widget color") {
                    WidgetColorGrid(selection: $model.settings.widgetColorID)
                }
                Section {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Favorites first within")
                            Spacer()
                            Text(USFormat.distance(meters: model.settings.favoritesRadiusMeters))
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Slider(value: $model.settings.favoritesRadiusMeters, in: Self.radiusRange)
                    }
                } footer: {
                    Text("A saved place wins over the nearest station when you're this close to it.")
                }
                Section {
                    Toggle("Show ➤ / ♥ in widgets", isOn: $model.settings.showPlaceIcons)
                    Toggle("Vacation mode", isOn: $model.settings.vacationMode)
                } header: {
                    Text("Widgets")
                } footer: {
                    Text("""
                        Each widget picks its own station: long-press it, then Edit Widget. \
                        ➤ Auto (a saved place you're near, else the nearest station), \
                        ♥ always one saved place.

                        Vacation mode: when the nearest station in "Auto widgets include" is over \
                        2 mi away, Auto widgets show "No transit nearby" and your first saved place.
                        """)
                }
                Section {
                    Toggle("Show service alerts", isOn: $model.settings.showAlerts)
                } footer: {
                    Text("⚠︎ on lines with delays or suspensions, in the app and widgets. Planned work isn't shown.")
                }
                Section("Organize") {
                    NavigationLink("Saved places order") { PinOrderView() }
                }
                Section("About") {
                    NavigationLink("Widget activity") { WidgetActivityView() }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func colorPreview(_ left: Color, _ right: Color) -> some View {
        HStack(spacing: 0) {
            left.frame(width: 18, height: 26)
            right.frame(width: 18, height: 26)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.secondary.opacity(0.5)))
    }
}

/// Side-by-side preview cards, each with a radio button.
struct ChoiceCards<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let content: (T) -> (title: String, preview: AnyView)

    var body: some View {
        HStack(spacing: 10) {
            ForEach(options, id: \.self) { option in
                let item = content(option)
                let selected = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 8) {
                        item.preview
                            .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity)
                            .padding(.vertical, 6)
                            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                        HStack(spacing: 4) {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(selected ? Color.accentColor : .secondary)
                            Text(item.title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)   // previews share the tallest one's height
        .padding(.vertical, 4)
    }
}

struct WidgetColorGrid: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 6), spacing: 10) {
            ForEach(WidgetPalette.swatches) { swatch in
                Button { selection = swatch.id } label: {
                    Circle()
                        .fill(swatch.color)
                        .overlay(Circle().stroke(.secondary.opacity(0.4)))
                        .overlay {
                            if swatch.id == selection {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(swatch.darkText ? Color.black : .white)
                            }
                        }
                        .frame(height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(swatch.name)
                .accessibilityAddTraits(swatch.id == selection ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }
}

/// Saved-place order: the Saved tab order and the Auto widget tie-break.
struct PinOrderView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(model.places) { Text($0.name) }
                .onMove { from, to in
                    var list = model.places
                    list.move(fromOffsets: from, toOffset: to)
                    model.setPlaces(list)
                }
        }
        .overlay {
            if model.places.isEmpty { ContentUnavailableView("No saved places", systemImage: "heart") }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Saved Places")
    }
}
