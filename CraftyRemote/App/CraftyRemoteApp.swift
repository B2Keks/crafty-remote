import SwiftUI

@main
struct CraftyRemoteApp: App {
    @State private var device: CraftyDevice
    @State private var settings = AppSettings()

    init() {
        // "-mock" launch argument: simulated device for UI tests without hardware.
        let useMock = ProcessInfo.processInfo.arguments.contains("-mock")
        let transport: CraftyTransport = useMock ? MockCraftyDevice() : CraftyBLEManager()
        _device = State(initialValue: CraftyDevice(transport: transport))
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(device)
                .environment(settings)
                .preferredColorScheme(settings.theme.colorScheme)
                .onAppear { device.start() }
        }
    }
}
