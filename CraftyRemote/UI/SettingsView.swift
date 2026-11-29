import SwiftUI

struct SettingsView: View {
    @Environment(CraftyDevice.self) private var device
    @State private var ledDraft: Double?
    @State private var findUntil: Date?

    private static let autoOffChoices = [30, 60, 90, 120, 180, 300, 600]

    var body: some View {
        Form {
            if !device.isConnected {
                Section {
                    Label("Nicht verbunden. Einstellungen sind erst nach dem Verbinden verfügbar.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }

            boostSection.disabled(!device.isConnected)
            deviceSection.disabled(!device.isConnected)
            findSection.disabled(!device.isConnected)
            appSection
            connectionSection
        }
        .navigationTitle("Einstellungen")
        .navigationBarTitleDisplayMode(.inline)
    }

    @Environment(AppSettings.self) private var settings

    private var appSection: some View {
        @Bindable var settings = settings
        return Section("App") {
            NavigationLink {
                PresetsView()
            } label: {
                LabeledContent("Presets", value: "\(settings.presets.count)")
            }
            Picker("Design", selection: $settings.theme) {
                ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
            }
            NavigationLink("Info & Diagnose") { InfoView() }
        }
    }

    // MARK: Sections

    private var boostSection: some View {
        Section {
            if let boost = device.boostOffset, let range = device.boostRange {
                Stepper(value: Binding(get: { boost }, set: { device.setBoostOffset($0) }), in: range) {
                    LabeledContent("Boost-Offset", value: "+\(boost) °C")
                }
                if let target = device.targetTemperature {
                    LabeledContent("Boost-Temperatur", value: "\(min(target + boost, CraftyProtocol.maxTargetPlusBoost)) °C")
                        .foregroundStyle(.secondary)
                }
            } else if device.targetTemperature == CraftyProtocol.targetRange.upperBound {
                Text("Bei 210 °C Zieltemperatur ist kein Boost-Offset möglich.")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Boost-Offset", value: "–")
            }
        } header: {
            Text("Boost")
        } footer: {
            Text("Boost und Superboost lassen sich nur über die Taste am Gerät aktivieren. Ziel + Boost ist auf 210 °C begrenzt.")
        }
    }

    private var deviceSection: some View {
        Section("Gerät") {
            VStack(alignment: .leading) {
                LabeledContent("LED-Helligkeit", value: ledText)
                HStack {
                    Image(systemName: "sun.min").foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { ledDraft ?? Double(device.ledBrightness ?? 0) },
                            set: { ledDraft = $0 }),
                        in: 0...100, step: 5,
                        onEditingChanged: { editing in
                            if !editing, let draft = ledDraft {
                                device.setLEDBrightness(Int(draft))
                                ledDraft = nil
                            }
                        }
                    )
                    .accessibilityLabel("LED-Helligkeit")
                    Image(systemName: "sun.max.fill").foregroundStyle(.secondary)
                }
                .disabled(device.ledBrightness == nil)
            }

            ps2Toggle("Vibration bei Bereit", value: \.vibrationEnabled, set: device.setVibration)
            ps2Toggle("Lade-LED", value: \.chargeLEDEnabled, set: device.setChargeLED)
            ps2Toggle("Permanentes Bluetooth", value: \.permanentBluetooth, set: device.setPermanentBluetooth)

            Picker("Auto-Off nach", selection: Binding(
                get: { device.autoOffTime ?? 0 },
                set: { device.setAutoOffTime(seconds: $0) })
            ) {
                if let current = device.autoOffTime, !Self.autoOffChoices.contains(current) {
                    Text(Self.format(seconds: current)).tag(current)
                }
                if device.autoOffTime == nil {
                    Text("–").tag(0)
                }
                ForEach(Self.autoOffChoices, id: \.self) { s in
                    Text(Self.format(seconds: s)).tag(s)
                }
            }
            .disabled(device.autoOffTime == nil)
        }
    }

    private var findSection: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = findUntil.map { Int($0.timeIntervalSince(context.date).rounded(.up)) } ?? 0
                let active = (device.projectStatus2?.findDeviceActive ?? false) || remaining > 0
                Button {
                    device.findDevice()
                    findUntil = Date().addingTimeInterval(30)
                } label: {
                    HStack {
                        Label(active ? "Gerät wird gesucht …" : "Gerät finden", systemImage: "dot.radiowaves.left.and.right")
                        Spacer()
                        if remaining > 0 {
                            Text("\(remaining) s").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(active || device.projectStatus2 == nil)
            }
        } footer: {
            Text("Der Crafty+ vibriert und blinkt. Endet nach 30 Sekunden automatisch.")
        }
    }

    private var connectionSection: some View {
        Section("Verbindung") {
            Button("Anderes Gerät suchen") { device.searchNewDevice() }
        }
    }

    // MARK: Helpers

    private var ledText: String {
        if let draft = ledDraft { return "\(Int(draft)) %" }
        return device.ledBrightness.map { "\($0) %" } ?? "–"
    }

    private func ps2Toggle(_ title: String, value: KeyPath<ProjectStatus2, Bool>, set: @escaping (Bool) -> Void) -> some View {
        Toggle(title, isOn: Binding(
            get: { device.projectStatus2?[keyPath: value] ?? false },
            set: { set($0) }))
            .disabled(device.projectStatus2 == nil)
    }

    static func format(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        if seconds % 60 == 0 { return "\(seconds / 60) min" }
        return "\(seconds / 60) min \(seconds % 60) s"
    }
}

#Preview {
    let device = CraftyDevice(transport: MockCraftyDevice())
    device.start()
    return NavigationStack { SettingsView() }.environment(device).environment(AppSettings())
}
