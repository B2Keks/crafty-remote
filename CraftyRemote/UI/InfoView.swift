import SwiftUI
import UIKit

struct InfoView: View {
    @Environment(CraftyDevice.self) private var device
    @State private var copied = false

    var body: some View {
        List {
            Section("Gerät") {
                row("Name", device.deviceName)
                row("Seriennummer", device.statusRegister?.serialNumber)
                row("BLE-/Firmware-Version", device.bleVersion)
                row("Betriebszeit", operatingTime)
                row("Temperatureinheit am Gerät", device.statusRegister.map { $0.fahrenheit ? "Fahrenheit" : "Celsius" })
                row("Modus", device.isConnected ? device.mode.rawValue : nil)
            }

            Section {
                if diagnostics.isEmpty {
                    Label("Keine Fehler gemeldet", systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                } else {
                    ForEach(diagnostics, id: \.self) { msg in
                        Label(msg, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
            } header: {
                Text("Diagnose")
            } footer: {
                Text("Die App zeigt immer °C an. Die Bedeutung einzelner Fehlerbits ist inoffiziell und nicht vollständig bekannt.")
            }

            Section {
                ForEach(rawRows) { raw in
                    LabeledContent(raw.name) {
                        Text(raw.hex).font(.caption.monospaced()).textSelection(.enabled)
                    }
                }
                Button(copied ? "Kopiert" : "Rohwerte kopieren") {
                    UIPasteboard.general.string = rawReport
                    copied = true
                }
                .disabled(rawRows.isEmpty)
            } header: {
                Text("Rohwerte")
            }

            Section("App") {
                row("Version", appVersion)
                Text("CraftyRemote arbeitet vollständig offline. Das Bluetooth-Protokoll ist inoffiziell (Reverse Engineering).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Info & Diagnose")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Data

    private func row(_ title: String, _ value: String?) -> some View {
        LabeledContent(title, value: value ?? "–")
    }

    private var operatingTime: String? {
        guard let h = device.operatingHours else { return nil }
        if let m = device.operatingMinutes { return "\(h) h \(m) min" }
        return "\(h) h"
    }

    private var diagnostics: [String] {
        var result: [String] = []
        if let ps = device.projectStatus1, ps.hasError {
            for bit in 0..<16 {
                let mask = UInt16(1) << UInt16(bit)
                guard ps.errorBits & mask != 0 else { continue }
                result.append("Projektstatus: Fehlerbit \(bit) (0x" + String(mask, radix: 16, uppercase: true) + ") gesetzt")
            }
        }
        if device.chargeState.chargeError {
            result.append("Ladefehler: Ladegerät oder Kabel prüfen (Akku-Status 2, 0x8000)")
        }
        return result
    }

    private struct RawRow: Identifiable {
        let name: String
        let hex: String
        var id: String { name }
    }

    private var rawRows: [RawRow] {
        CraftyCharacteristic.allCases.compactMap { c in
            guard let data = device.rawValues[c] else { return nil }
            let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
            let name = "0x" + String(c.rawValue, radix: 16, uppercase: true) + " \(c)"
            return RawRow(name: name, hex: hex.isEmpty ? "(leer)" : hex)
        }
    }

    private var rawReport: String {
        var lines = ["CraftyRemote Diagnose", "Version: \(appVersion)"]
        if let s = device.statusRegister?.serialNumber { lines.append("Seriennummer: \(s)") }
        if let v = device.bleVersion { lines.append("BLE-Version: \(v)") }
        lines += rawRows.map { "\($0.name): \($0.hex)" }
        lines += diagnostics
        return lines.joined(separator: "\n")
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
