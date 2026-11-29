import Foundation

/// Simulated Crafty+ for previews and UI tests. Speaks the same byte protocol as the real device,
/// so the whole decode path is exercised. Heats ~3 °C/s towards the target, drains battery slowly.
@MainActor
final class MockCraftyDevice: CraftyTransport {

    var onEvent: (@MainActor (TransportEvent) -> Void)?

    private var registers: [CraftyCharacteristic: Data] = [:]
    private var current: Double = 24
    private var target = 185
    private var boost = 10
    private var heating = false
    private var battery = 78
    private var projectStatus2: UInt16 = 0x0000
    private var ticker: Task<Void, Never>?
    private var connected = false

    init(heating: Bool = false, current: Double = 24) {
        self.heating = heating
        self.current = current
        var serial = Data("CY000001".utf8)
        serial.append(CraftyProtocol.encodeUInt16(0x0004))
        registers[.statusRegister] = serial
        registers[.ledBrightness] = CraftyProtocol.encodeUInt16(60)
        registers[.autoOffTime] = CraftyProtocol.encodeUInt16(120)
        registers[.bleVersion] = Data("V04.26".utf8)
        registers[.operatingHours] = CraftyProtocol.encodeUInt16(42)
        registers[.operatingMinutes] = CraftyProtocol.encodeUInt16(17)
        registers[.powerStatus] = CraftyProtocol.encodeUInt16(0)
        registers[.batteryStatus1] = CraftyProtocol.encodeUInt16(0)
        registers[.batteryStatus2] = CraftyProtocol.encodeUInt16(0)
        syncRegisters()
    }

    func start() {
        guard !connected else { return }
        onEvent?(.state(.scanning))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            self.connected = true
            self.onEvent?(.deviceName("CRAFTY+ Demo"))
            self.onEvent?(.state(.connected))
            self.onEvent?(.ready)
            self.startTicker()
        }
    }

    func reconnect() { start() }

    func disconnect() {
        connected = false
        ticker?.cancel()
        onEvent?(.state(.disconnected))
    }

    func forgetDevice() { disconnect() }

    func read(_ characteristic: CraftyCharacteristic) async throws -> Data {
        guard connected else { throw TransportError.notConnected }
        guard let data = registers[characteristic] else { throw TransportError.characteristicMissing(characteristic) }
        return data
    }

    func write(_ write: CraftyWrite) async throws {
        guard write.characteristic.isWritable else { throw TransportError.notWritable(write.characteristic) }
        guard connected else { throw TransportError.notConnected }
        switch write.characteristic {
        case .heaterOn: heating = true
        case .heaterOff: heating = false
        case .targetTemperature:
            if let t = CraftyProtocol.decodeTemperature(write.data) { target = Int(t) }
        case .boostOffset:
            if let b = CraftyProtocol.decodeTemperature(write.data) { boost = Int(b) }
        case .projectStatus2:
            projectStatus2 = CraftyProtocol.decodeUInt16(write.data) ?? projectStatus2
        default:
            registers[write.characteristic] = write.data
        }
        syncRegisters()
        for c in [CraftyCharacteristic.projectStatus1, .projectStatus2, .targetTemperature, .boostOffset, write.characteristic] {
            if let data = registers[c] { onEvent?(.value(c, data)) }
        }
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { @MainActor [weak self] in
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.connected else { return }
                tick += 1
                let goal = self.heating ? Double(self.target) : 24
                let step = self.heating ? 1.5 : 0.8
                if abs(goal - self.current) <= step { self.current = goal }
                else { self.current += goal > self.current ? step : -step }
                if tick % 60 == 0 { self.battery = max(0, self.battery - 1) }
                self.syncRegisters()
                for c in [CraftyCharacteristic.currentTemperature, .projectStatus1, .battery] {
                    if let data = self.registers[c] { self.onEvent?(.value(c, data)) }
                }
            }
        }
    }

    private func syncRegisters() {
        registers[.currentTemperature] = CraftyProtocol.encodeUInt16(UInt16(max(0, current * 10)))
        registers[.targetTemperature] = CraftyProtocol.encodeTemperature(target)
        registers[.boostOffset] = CraftyProtocol.encodeTemperature(boost)
        registers[.battery] = Data([UInt8(battery)])
        var ps1: UInt16 = 0
        if heating { ps1 |= CraftyProtocol.ProjectStatus1Bit.active }
        if heating && abs(current - Double(target)) < 1 { ps1 |= CraftyProtocol.ProjectStatus1Bit.ready }
        registers[.projectStatus1] = CraftyProtocol.encodeUInt16(ps1)
        registers[.projectStatus2] = CraftyProtocol.encodeUInt16(projectStatus2)
    }
}
