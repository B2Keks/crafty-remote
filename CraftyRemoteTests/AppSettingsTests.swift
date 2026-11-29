import XCTest
@testable import CraftyRemote

@MainActor
final class AppSettingsTests: XCTestCase {

    private func freshDefaults() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testDefaultsAndPersistence() {
        let d = freshDefaults()
        let s = AppSettings(defaults: d)
        XCTAssertEqual(s.theme, .system)
        XCTAssertEqual(s.presets, AppSettings.defaultPresets)

        s.theme = .dark
        s.addPreset(name: "  Test  ", temperature: 190)
        let reloaded = AppSettings(defaults: d)
        XCTAssertEqual(reloaded.theme, .dark)
        XCTAssertEqual(reloaded.presets.last?.name, "Test")
        XCTAssertEqual(reloaded.presets.last?.temperature, 190)
    }

    func testPresetsAreClamped() {
        let s = AppSettings(defaults: freshDefaults())
        s.addPreset(name: "", temperature: 500)
        XCTAssertEqual(s.presets.last?.temperature, 210)
        XCTAssertEqual(s.presets.last?.name, "210 °C")
        s.addPreset(name: "Low", temperature: 5)
        XCTAssertEqual(s.presets.last?.temperature, 40)
    }

    func testMoveAndDelete() {
        let s = AppSettings(defaults: freshDefaults())
        s.movePresets(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(s.presets.map(\.name), ["Mittel", "Kräftig", "Mild"])
        s.deletePresets(at: IndexSet(integer: 0))
        XCTAssertEqual(s.presets.map(\.name), ["Kräftig", "Mild"])
    }
}
