import SwiftUI

struct StatusBar: View {
    @Environment(CraftyDevice.self) private var device

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(device.deviceName ?? "Crafty+")
                    .font(.headline)
                HStack(spacing: 6) {
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                    Text(device.connectionState.label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if device.isConnected, device.mode != .normal {
                        Text(device.mode.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                    }
                }
            }
            Spacer()
            if device.isConnected, let battery = device.battery {
                HStack(spacing: 4) {
                    Image(systemName: batterySymbol(battery))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(battery <= 15 && !device.chargeState.chargerConnected ? Color.red : Color.primary)
                    Text("\(battery) %")
                        .font(.subheadline.monospacedDigit())
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Akku \(battery) Prozent\(device.chargeState.isCharging ? ", lädt" : "")")
            }
        }
    }

    private var dotColor: Color {
        switch device.connectionState {
        case .connected: return .green
        case .scanning, .connecting, .idle: return .orange
        default: return .red
        }
    }

    private func batterySymbol(_ level: Int) -> String {
        if device.chargeState.chargerConnected { return "battery.100percent.bolt" }
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

extension ConnectionState {
    var label: String {
        switch self {
        case .bluetoothOff: return "Bluetooth aus"
        case .unauthorized: return "Keine Berechtigung"
        case .unsupported: return "Nicht unterstützt"
        case .idle: return "Bereit zum Verbinden"
        case .scanning: return "Suche …"
        case .connecting: return "Verbinde …"
        case .connected: return "Verbunden"
        case .disconnected: return "Verbindung verloren"
        case .notFound: return "Nicht gefunden"
        }
    }
}
