import SwiftUI

struct PresetsView: View {
    @Environment(AppSettings.self) private var settings
    @State private var editing: TemperaturePreset?
    @State private var isAdding = false

    var body: some View {
        List {
            Section {
                ForEach(settings.presets) { preset in
                    Button {
                        editing = preset
                    } label: {
                        LabeledContent(preset.name, value: "\(preset.temperature) °C")
                            .foregroundStyle(.primary)
                    }
                }
                .onMove { settings.movePresets(from: $0, to: $1) }
                .onDelete { settings.deletePresets(at: $0) }
            } footer: {
                Text("Tippe auf dem Startbildschirm auf ein Preset, um die Zieltemperatur sofort zu setzen. Ziehen zum Sortieren, wischen zum Löschen.")
            }
        }
        .navigationTitle("Presets")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { isAdding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Preset hinzufügen")
            }
        }
        .sheet(item: $editing) { preset in
            PresetEditor(preset: preset, title: "Preset bearbeiten") { settings.update($0) }
        }
        .sheet(isPresented: $isAdding) {
            PresetEditor(preset: TemperaturePreset(name: "", temperature: 185), title: "Neues Preset") {
                settings.addPreset(name: $0.name, temperature: $0.temperature)
            }
        }
    }
}

struct PresetEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var preset: TemperaturePreset
    var title: String
    var onSave: (TemperaturePreset) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $preset.name)
                Stepper(value: $preset.temperature, in: CraftyProtocol.targetRange) {
                    LabeledContent("Temperatur", value: "\(preset.temperature) °C")
                }
                Slider(value: Binding(
                    get: { Double(preset.temperature) },
                    set: { preset.temperature = Int($0.rounded()) }),
                       in: Double(CraftyProtocol.targetRange.lowerBound)...Double(CraftyProtocol.targetRange.upperBound),
                       step: 1)
                    .accessibilityLabel("Temperatur")
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { onSave(preset); dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Horizontal chip row on the home screen.
struct PresetChips: View {
    @Environment(AppSettings.self) private var settings
    var currentTarget: Int?
    var onSelect: (TemperaturePreset) -> Void

    var body: some View {
        if !settings.presets.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(settings.presets) { preset in
                        let selected = preset.temperature == currentTarget
                        Button { onSelect(preset) } label: {
                            VStack(spacing: 0) {
                                Text(preset.name).font(.caption.weight(.medium))
                                Text("\(preset.temperature)°").font(.system(.subheadline, design: .rounded).weight(.semibold))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .background(Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(preset.name), \(preset.temperature) Grad")
                    }
                }
                .padding(.horizontal, 2)
            }
        }
    }
}
