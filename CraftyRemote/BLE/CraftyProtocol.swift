import Foundation

/// Pure protocol layer for the Storz & Bickel Crafty/Crafty+ (unofficial, reverse engineered).
/// No CoreBluetooth here: bytes in, values out, and vice versa. See PLAN.md section 5.
enum CraftyProtocol {

    // MARK: - UUIDs

    static let uuidSuffix = "-4C45-4B43-4942-265A524F5453"
    static let deviceNamePrefix = "CRAFTY"

    static func uuidString(_ short: UInt16) -> String {
        String(format: "%08X", short) + uuidSuffix
    }

    static let serviceUUIDStrings: [String] = [0x01, 0x02, 0x03].map { uuidString($0) }

    // MARK: - Limits (CLAUDE.md safety rules)

    static let targetRange = 40...210
    static let boostRange = 1...99
    static let maxTargetPlusBoost = 210
    static let ledRange = 0...100
    /// Not documented upstream; deliberately conservative. 0 (auto-off disabled) is never written.
    static let autoOffRange = 30...600
    static let securityCode: UInt16 = 815

    // MARK: - Masks

    enum StatusRegisterBit {
        static let vibrationOnReady: UInt16 = 0x0004
        static let fahrenheit: UInt16 = 0x0008
    }

    enum ProjectStatus1Bit {
        static let active: UInt16 = 0x0010
        static let boost: UInt16 = 0x0020
        static let superboost: UInt16 = 0x0040
        static let ready: UInt16 = 0x0100
        static let errorMask: UInt16 = 0x2008
    }

    enum ProjectStatus2Bit {
        static let vibrationDisabled: UInt16 = 0x0001
        static let chargeLEDDisabled: UInt16 = 0x0002
        static let targetReached: UInt16 = 0x0004
        static let findDevice: UInt16 = 0x0008
        static let autoBluetoothShutdown: UInt16 = 0x1000
    }

    enum ChargeBit {
        static let chargerConnected: UInt16 = 0x0001   // 0x83
        static let batteryFull: UInt16 = 0x0050        // 0x63, bits 4 + 6
        static let chargerSupplying: UInt16 = 0x2000   // 0x73
        static let chargeError: UInt16 = 0x8000        // 0x73
    }

    // MARK: - Primitive encoding

    static func decodeUInt16(_ data: Data, offset: Int = 0) -> UInt16? {
        let bytes = [UInt8](data)
        guard offset >= 0, bytes.count >= offset + 2 else { return nil }
        return UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    static func encodeUInt16(_ value: UInt16) -> Data {
        Data([UInt8(value & 0xFF), UInt8(value >> 8)])
    }

    /// Temperature in 1/10 °C → °C.
    static func decodeTemperature(_ data: Data) -> Double? {
        decodeUInt16(data).map { Double($0) / 10.0 }
    }

    /// Whole °C → uint16 ×10. Callers must clamp first.
    static func encodeTemperature(_ celsius: Int) -> Data {
        encodeUInt16(UInt16(clamping: celsius * 10))
    }

    static func decodeBattery(_ data: Data) -> Int? {
        guard let first = data.first else { return nil }
        return Int(min(first, 100))
    }

    static func decodeString(_ data: Data) -> String? {
        let trimmed = data.prefix { $0 != 0 }
        guard let s = String(data: trimmed, encoding: .utf8) ?? String(data: trimmed, encoding: .ascii) else {
            return nil
        }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    // MARK: - Clamping

    static func clampTarget(_ celsius: Int) -> Int {
        min(max(celsius, targetRange.lowerBound), targetRange.upperBound)
    }

    /// Clamps the boost offset to 1–99 and target + boost ≤ 210.
    /// Returns nil if no valid offset exists for this target (target ≥ 210) – then nothing is written.
    static func clampBoost(_ offset: Int, target: Int) -> Int? {
        let upper = min(boostRange.upperBound, maxTargetPlusBoost - clampTarget(target))
        guard upper >= boostRange.lowerBound else { return nil }
        return min(max(offset, boostRange.lowerBound), upper)
    }

    static func clampLED(_ value: Int) -> Int {
        min(max(value, ledRange.lowerBound), ledRange.upperBound)
    }

    static func clampAutoOff(_ seconds: Int) -> Int {
        min(max(seconds, autoOffRange.lowerBound), autoOffRange.upperBound)
    }

    // MARK: - Register helpers (read-modify-write)

    /// Changes only the bits in `mask`; all other bits are preserved.
    static func setBits(_ value: UInt16, mask: UInt16, on: Bool) -> UInt16 {
        on ? (value | mask) : (value & ~mask)
    }
}

// MARK: - Characteristics

enum CraftyCharacteristic: UInt16, CaseIterable, Sendable {
    case currentTemperature = 0x11
    case targetTemperature = 0x21
    case operatingHours = 0x23
    case boostOffset = 0x31
    case battery = 0x41
    case ledBrightness = 0x51
    case statusRegister = 0x52
    case autoOffTime = 0x61
    case batteryStatus1 = 0x63
    case autoOffCountdown = 0x71
    case bleVersion = 0x72
    case batteryStatus2 = 0x73
    case heaterOn = 0x81
    case powerStatus = 0x83
    case heaterOff = 0x91
    case projectStatus1 = 0x93
    case securityCode = 0x1B3
    case projectStatus2 = 0x1C3
    case operatingMinutes = 0x1E3

    var uuidString: String { CraftyProtocol.uuidString(rawValue) }

    /// Only characteristics documented as writable in PLAN.md 5.2. 0x93 is explicitly NOT writable.
    var isWritable: Bool {
        switch self {
        case .targetTemperature, .boostOffset, .ledBrightness, .autoOffTime,
             .heaterOn, .heaterOff, .securityCode, .projectStatus2:
            return true
        default:
            return false
        }
    }

    static let notifyOnConnect: [CraftyCharacteristic] = [
        .currentTemperature, .battery, .statusRegister, .projectStatus1,
        .projectStatus2, .batteryStatus1, .batteryStatus2, .autoOffCountdown,
    ]

    static let readOnConnect: [CraftyCharacteristic] = [
        .currentTemperature, .battery, .statusRegister, .projectStatus1, .projectStatus2,
        .batteryStatus1, .batteryStatus2,
        .targetTemperature, .boostOffset, .ledBrightness, .autoOffTime, .powerStatus,
        .bleVersion, .operatingHours, .operatingMinutes,
    ]

    init?(uuidString: String) {
        guard let match = Self.allCases.first(where: { $0.uuidString.caseInsensitiveCompare(uuidString) == .orderedSame }) else {
            return nil
        }
        self = match
    }
}

// MARK: - Decoded registers

struct StatusRegister: Equatable, Sendable {
    var serialNumber: String?
    var raw: UInt16

    var vibrationOnReady: Bool { raw & CraftyProtocol.StatusRegisterBit.vibrationOnReady != 0 }
    var fahrenheit: Bool { raw & CraftyProtocol.StatusRegisterBit.fahrenheit != 0 }

    /// 10+ bytes: 8 bytes ASCII serial + uint16. 2–9 bytes: uint16 only.
    init?(data: Data) {
        if data.count >= 10 {
            guard let value = CraftyProtocol.decodeUInt16(data, offset: 8) else { return nil }
            serialNumber = CraftyProtocol.decodeString(data.prefix(8))
            raw = value
        } else if let value = CraftyProtocol.decodeUInt16(data) {
            serialNumber = nil
            raw = value
        } else {
            return nil
        }
    }

    init(serialNumber: String?, raw: UInt16) {
        self.serialNumber = serialNumber
        self.raw = raw
    }
}

struct ProjectStatus1: Equatable, Sendable {
    var raw: UInt16
    typealias B = CraftyProtocol.ProjectStatus1Bit

    var isHeating: Bool { raw & B.active != 0 }
    var isBoost: Bool { raw & B.boost != 0 }
    var isSuperboost: Bool { raw & B.superboost != 0 }
    var isReady: Bool { raw & B.ready != 0 }
    var errorBits: UInt16 { raw & B.errorMask }
    var hasError: Bool { errorBits != 0 }

    init(raw: UInt16) { self.raw = raw }
    init?(data: Data) {
        guard let v = CraftyProtocol.decodeUInt16(data) else { return nil }
        raw = v
    }
}

struct ProjectStatus2: Equatable, Sendable {
    var raw: UInt16
    typealias B = CraftyProtocol.ProjectStatus2Bit

    var vibrationEnabled: Bool { raw & B.vibrationDisabled == 0 }
    var chargeLEDEnabled: Bool { raw & B.chargeLEDDisabled == 0 }
    var targetReached: Bool { raw & B.targetReached != 0 }
    var findDeviceActive: Bool { raw & B.findDevice != 0 }
    var permanentBluetooth: Bool { raw & B.autoBluetoothShutdown == 0 }

    init(raw: UInt16) { self.raw = raw }
    init?(data: Data) {
        guard let v = CraftyProtocol.decodeUInt16(data) else { return nil }
        raw = v
    }

    // Read-modify-write: each returns the full new register value with only one bit changed.
    func settingVibration(_ enabled: Bool) -> UInt16 {
        CraftyProtocol.setBits(raw, mask: B.vibrationDisabled, on: !enabled)
    }
    func settingChargeLED(_ enabled: Bool) -> UInt16 {
        CraftyProtocol.setBits(raw, mask: B.chargeLEDDisabled, on: !enabled)
    }
    func settingPermanentBluetooth(_ enabled: Bool) -> UInt16 {
        CraftyProtocol.setBits(raw, mask: B.autoBluetoothShutdown, on: !enabled)
    }
    func settingFindDevice() -> UInt16 {
        CraftyProtocol.setBits(raw, mask: B.findDevice, on: true)
    }
}

enum OperatingMode: String, Sendable {
    case normal = "Normal"
    case boost = "Boost"
    case superboost = "Superboost"

    init(_ status: ProjectStatus1) {
        if status.isSuperboost { self = .superboost }
        else if status.isBoost { self = .boost }
        else { self = .normal }
    }
}

struct ChargeState: Equatable, Sendable {
    var powerStatus: UInt16?
    var batteryStatus1: UInt16?
    var batteryStatus2: UInt16?
    typealias B = CraftyProtocol.ChargeBit

    var chargerConnected: Bool {
        (powerStatus ?? 0) & B.chargerConnected != 0 || (batteryStatus2 ?? 0) & B.chargerSupplying != 0
    }
    var batteryFull: Bool {
        chargerConnected && (batteryStatus1 ?? 0) & B.batteryFull == B.batteryFull
    }
    var isCharging: Bool { chargerConnected && !batteryFull }
    var chargeError: Bool { (batteryStatus2 ?? 0) & B.chargeError != 0 }
}

// MARK: - Write commands

/// A single write: target characteristic and payload.
struct CraftyWrite: Equatable, Sendable {
    let characteristic: CraftyCharacteristic
    let data: Data
}

/// Builds the exact, clamped write sequence for each user command.
/// Everything that ever goes to the device passes through here.
enum CraftyCommand: Equatable, Sendable {
    case heaterOn
    case heaterOff
    /// `currentBoost`: last known boost offset; rewritten after the target (official app behaviour).
    case setTarget(Int, currentBoost: Int?)
    case setBoost(Int, currentTarget: Int)
    case setLED(Int)
    case setAutoOff(seconds: Int)
    /// Full new value for 0x1C3, built from a freshly read value via `ProjectStatus2.setting…`.
    case writeProjectStatus2(UInt16)

    var writes: [CraftyWrite] {
        switch self {
        case .heaterOn:
            return [CraftyWrite(characteristic: .heaterOn, data: Data([0x00, 0x00]))]
        case .heaterOff:
            return [CraftyWrite(characteristic: .heaterOff, data: Data([0x00, 0x00]))]
        case let .setTarget(value, currentBoost):
            let target = CraftyProtocol.clampTarget(value)
            var result = [CraftyWrite(characteristic: .targetTemperature, data: CraftyProtocol.encodeTemperature(target))]
            if let currentBoost, let boost = CraftyProtocol.clampBoost(currentBoost, target: target) {
                result.append(CraftyWrite(characteristic: .boostOffset, data: CraftyProtocol.encodeTemperature(boost)))
            }
            return result
        case let .setBoost(value, currentTarget):
            guard let boost = CraftyProtocol.clampBoost(value, target: currentTarget) else { return [] }
            return [CraftyWrite(characteristic: .boostOffset, data: CraftyProtocol.encodeTemperature(boost))]
        case let .setLED(value):
            return [CraftyWrite(characteristic: .ledBrightness,
                                data: CraftyProtocol.encodeUInt16(UInt16(CraftyProtocol.clampLED(value))))]
        case let .setAutoOff(seconds):
            return [
                CraftyWrite(characteristic: .securityCode, data: CraftyProtocol.encodeUInt16(CraftyProtocol.securityCode)),
                CraftyWrite(characteristic: .autoOffTime,
                            data: CraftyProtocol.encodeUInt16(UInt16(CraftyProtocol.clampAutoOff(seconds)))),
            ]
        case let .writeProjectStatus2(value):
            return [CraftyWrite(characteristic: .projectStatus2, data: CraftyProtocol.encodeUInt16(value))]
        }
    }
}
