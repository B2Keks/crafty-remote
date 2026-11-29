import SwiftUI

struct HomeView: View {
    @Environment(CraftyDevice.self) private var device
    @State private var dragTarget: Int?

    private var displayedTarget: Int {
        dragTarget ?? device.targetTemperature ?? CraftyProtocol.targetRange.lowerBound
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                StatusBar()
                banners

                if device.isConnected {
                    connectedContent
                } else {
                    ConnectionStateView()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .animation(.default, value: device.isConnected)
            .sensoryFeedback(.selection, trigger: displayedTarget)
            .sensoryFeedback(trigger: device.isReady) { old, new in
                (new && !old) ? .success : nil
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: Connected

    @ViewBuilder private var connectedContent: some View {
        Spacer(minLength: 0)

        TemperatureDial(
            current: device.currentTemperature,
            target: displayedTarget,
            isHeating: device.isHeating,
            isReady: device.isReady,
            isEnabled: device.targetTemperature != nil,
            onDrag: { dragTarget = $0 },
            onCommit: { value in
                device.setTargetTemperature(value, debounce: .zero)
                dragTarget = nil
            }
        )
        .frame(maxWidth: 360)

        stepper

        PresetChips(currentTarget: device.targetTemperature) { preset in
            device.setTargetTemperature(preset.temperature, debounce: .zero)
        }
        .disabled(device.targetTemperature == nil)

        Spacer(minLength: 0)

        heatButton
    }

    private var stepper: some View {
        HStack(spacing: 40) {
            stepButton(systemImage: "minus", delta: -1)
            stepButton(systemImage: "plus", delta: 1)
        }
        .disabled(device.targetTemperature == nil)
    }

    private func stepButton(systemImage: String, delta: Int) -> some View {
        Button {
            device.adjustTarget(by: delta)
        } label: {
            Image(systemName: systemImage)
                .font(.title2.weight(.semibold))
                .frame(width: 64, height: 64)
                .background(Circle().fill(Color.secondary.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(delta > 0 ? "Ziel erhöhen" : "Ziel verringern")
    }

    private var heatButton: some View {
        Button {
            device.setHeater(!device.isHeating)
        } label: {
            Label(heatTitle, systemImage: device.isHeating ? "power" : "flame.fill")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 60)
                .foregroundStyle(device.isHeating ? Color.white : Color.accentColor)
                .background(
                    Capsule().fill(heatColor)
                )
        }
        .buttonStyle(.plain)
        .animation(.easeInOut, value: device.isReady)
    }

    private var heatTitle: String {
        if device.isReady { return "Bereit · Heizung aus" }
        return device.isHeating ? "Heizung aus" : "Heizen"
    }

    private var heatColor: Color {
        if device.isReady { return .green }
        if device.isHeating { return .accentColor }
        return Color.accentColor.opacity(0.15)
    }

    // MARK: Banners

    @ViewBuilder private var banners: some View {
        if device.isConnected, let ps = device.projectStatus1, ps.hasError {
            Banner(text: String(format: "Gerät meldet einen Fehler (0x%04X). Details unter Info.", ps.errorBits),
                   systemImage: "exclamationmark.triangle.fill", color: .red)
        }
        if device.isConnected, device.chargeState.chargeError {
            Banner(text: "Ladefehler: Ladegerät oder Kabel prüfen.", systemImage: "bolt.trianglebadge.exclamationmark.fill", color: .orange)
        }
        if let error = device.lastError {
            Banner(text: error, systemImage: "xmark.octagon.fill", color: .red) { device.clearError() }
        }
    }
}

struct Banner: View {
    var text: String
    var systemImage: String
    var color: Color
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(color)
            Text(text).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) { Image(systemName: "xmark").font(.caption.weight(.bold)) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Schließen")
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.12)))
    }
}

#Preview {
    let device = CraftyDevice(transport: MockCraftyDevice(heating: true, current: 120))
    device.start()
    return HomeView().environment(device).environment(AppSettings())
}
