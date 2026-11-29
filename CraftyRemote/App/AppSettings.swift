import Foundation
import Observation
import SwiftUI

struct TemperaturePreset: Identifiable, Codable, Equatable, Hashable {
    var id = UUID()
    var name: String
    var temperature: Int
}

enum AppTheme: String, CaseIterable, Identifiable, Codable {
    case system, light, dark
    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Hell"
        case .dark: return "Dunkel"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Local app preferences (UserDefaults only, nothing leaves the device).
@MainActor
@Observable
final class AppSettings {
    private enum Key {
        static let theme = "theme"
        static let presets = "presets"
    }

    static let defaultPresets = [
        TemperaturePreset(name: "Mild", temperature: 170),
        TemperaturePreset(name: "Mittel", temperature: 185),
        TemperaturePreset(name: "Kräftig", temperature: 200),
    ]

    @ObservationIgnored private let defaults: UserDefaults

    var theme: AppTheme {
        didSet { defaults.set(theme.rawValue, forKey: Key.theme) }
    }

    var presets: [TemperaturePreset] {
        didSet { savePresets() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        theme = defaults.string(forKey: Key.theme).flatMap(AppTheme.init(rawValue:)) ?? .system
        if let data = defaults.data(forKey: Key.presets),
           let decoded = try? JSONDecoder().decode([TemperaturePreset].self, from: data) {
            presets = decoded.map { Self.sanitized($0) }
        } else {
            presets = Self.defaultPresets
        }
    }

    func addPreset(name: String, temperature: Int) {
        presets.append(Self.sanitized(TemperaturePreset(name: name, temperature: temperature)))
    }

    func update(_ preset: TemperaturePreset) {
        guard let index = presets.firstIndex(where: { $0.id == preset.id }) else { return }
        presets[index] = Self.sanitized(preset)
    }

    func movePresets(from source: IndexSet, to destination: Int) {
        presets.move(fromOffsets: source, toOffset: destination)
    }

    func deletePresets(at offsets: IndexSet) {
        presets.remove(atOffsets: offsets)
    }

    static func sanitized(_ preset: TemperaturePreset) -> TemperaturePreset {
        var p = preset
        p.temperature = CraftyProtocol.clampTarget(p.temperature)
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.name.isEmpty { p.name = "\(p.temperature) °C" }
        return p
    }

    private func savePresets() {
        if let data = try? JSONEncoder().encode(presets) {
            defaults.set(data, forKey: Key.presets)
        }
    }
}
