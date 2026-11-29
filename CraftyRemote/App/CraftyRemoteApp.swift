import SwiftUI

@main
struct CraftyRemoteApp: App {
    @State private var device: CraftyDevice

    init() {
        let useMock = ProcessInfo.processInfo.arguments.contains("-mock")
        let transport: CraftyTransport = useMock ? MockCraftyDevice() : CraftyBLEManager()
        _device = State(initialValue: CraftyDevice(transport: transport))
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(device)
                .onAppear { device.start() }
        }
    }
}
