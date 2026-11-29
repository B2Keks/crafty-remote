import SwiftUI

@main
struct CraftyRemoteApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "flame.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("CraftyRemote")
                .font(.system(.largeTitle, design: .rounded).bold())
            Text("Pipeline steht. Bluetooth folgt in M1.")
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
