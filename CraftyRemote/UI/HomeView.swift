import SwiftUI

/// M1: simple functional control screen.
struct HomeView: View {
    @Environment(CraftyDevice.self) private var device

    var body: some View {
        NavigationStack {
            List {
                Section("Verbindung") {
                    LabeledContent("Status", value: statusText)
                    if let name = device.deviceName {
                        LabeledContent("Gerät", value: name)
                    }
                    if device.connectionState == .disconnected {
                        Button("Erneut verbinden") { device.reconnect() }
                    }
                }

                Section("Temperatur") {
                    LabeledContent("Ist", value: device.currentTemperature.map { String(format: "%.1f °C", $0) } ?? "–")
                    HStack {
                        Text("Ziel")
                        Spacer()
                        Button { device.adjustTarget(by: -1) } label: { Image(systemName: "minus.circle.fill") }
                            .buttonStyle(.borderless)
                        Text(device.targetTemperature.map { "\($0) °C" } ?? "–")
                            .monospacedDigit()
                            .frame(minWidth: 70)
                        Button { device.adjustTarget(by: 1) } label: { Image(systemName: "plus.circle.fill") }
                            .buttonStyle(.borderless)
                    }
                    .font(.title3)
                    .disabled(!device.isConnected || device.targetTemperature == nil)
                }

                Section("Status") {
                    LabeledContent("Akku", value: device.battery.map { "\($0) %" } ?? "–")
                    LabeledContent("Heizung", value: device.isHeating ? "An" : "Aus")
                    LabeledContent("Bereit", value: device.isReady ? "Ja" : "Nein")
                }

                Section {
                    Button(device.isHeating ? "Heizung aus" : "Heizung an") {
                        device.setHeater(!device.isHeating)
                    }
                    .disabled(!device.isConnected)
                }

                if let error = device.lastError {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("CraftyRemote")
        }
    }

    private var statusText: String {
        switch device.connectionState {
        case .bluetoothOff: return "Bluetooth aus"
        case .unauthorized: return "Keine Berechtigung"
        case .unsupported: return "Nicht unterstützt"
        case .idle: return "Bereit"
        case .scanning: return "Suche …"
        case .connecting: return "Verbinde …"
        case .connected: return "Verbunden"
        case .disconnected: return "Getrennt"
        }
    }
}

#Preview {
    HomeView().environment(CraftyDevice(transport: MockCraftyDevice()))
}
