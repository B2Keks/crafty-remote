import SwiftUI
import UIKit

/// Shown instead of the dial whenever there is no usable connection, with a clear next step.
struct ConnectionStateView: View {
    @Environment(CraftyDevice.self) private var device
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            icon
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .frame(height: 70)
            Text(title)
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            actions
                .padding(.top, 8)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var icon: some View {
        switch device.connectionState {
        case .scanning, .connecting, .idle:
            ProgressView().controlSize(.large)
        case .bluetoothOff, .unsupported:
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
        case .unauthorized:
            Image(systemName: "lock.shield")
        case .notFound:
            Image(systemName: "magnifyingglass")
        case .disconnected:
            Image(systemName: "bolt.horizontal.circle")
        case .connected:
            EmptyView()
        }
    }

    private var title: String {
        switch device.connectionState {
        case .idle, .scanning: return "Suche Crafty+ …"
        case .connecting: return "Verbinde …"
        case .bluetoothOff: return "Bluetooth ist aus"
        case .unauthorized: return "Kein Bluetooth-Zugriff"
        case .unsupported: return "Bluetooth nicht verfügbar"
        case .notFound: return "Kein Gerät gefunden"
        case .disconnected: return "Verbindung verloren"
        case .connected: return ""
        }
    }

    private var message: String {
        switch device.connectionState {
        case .idle, .scanning, .connecting:
            return "Schalte den Crafty+ ein und halte ihn in die Nähe des iPhones."
        case .bluetoothOff:
            return "Schalte Bluetooth im Kontrollzentrum oder in den Einstellungen ein."
        case .unauthorized:
            return "Erlaube CraftyRemote in den Einstellungen den Zugriff auf Bluetooth."
        case .unsupported:
            return "Dieses Gerät unterstützt Bluetooth Low Energy nicht."
        case .notFound:
            return "Schalte den Crafty+ ein und halte ihn in die Nähe. Die Suche läuft im Hintergrund weiter."
        case .disconnected:
            return "Die App verbindet sich automatisch neu, sobald der Crafty+ erreichbar ist."
        case .connected:
            return ""
        }
    }

    @ViewBuilder private var actions: some View {
        switch device.connectionState {
        case .unauthorized, .bluetoothOff:
            Button("Einstellungen öffnen") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.borderedProminent)
        case .notFound:
            VStack(spacing: 10) {
                Button("Erneut versuchen") { device.reconnect() }
                    .buttonStyle(.borderedProminent)
                Button("Anderes Gerät suchen") { device.searchNewDevice() }
            }
        case .disconnected:
            Button("Erneut verbinden") { device.reconnect() }
                .buttonStyle(.borderedProminent)
        default:
            EmptyView()
        }
    }
}
