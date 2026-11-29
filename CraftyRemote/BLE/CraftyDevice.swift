import Foundation
import Observation

/// Single source of truth for UI state. Translates transport events into typed values and
/// user intents into clamped write sequences (`CraftyCommand`).
@MainActor
@Observable
final class CraftyDevice {

    // MARK: Connection
    private(set) var connectionState: ConnectionState = .idle
    private(set) var deviceName: String?
    private(set) var lastError: String?

    // MARK: Live values
    private(set) var currentTemperature: Double?
    private(set) var targetTemperature: Int?
    private(set) var boostOffset: Int?
    private(set) var battery: Int?
    private(set) var ledBrightness: Int?
    private(set) var autoOffTime: Int?
    private(set) var autoOffCountdown: Int?
    private(set) var statusRegister: StatusRegister?
    private(set) var projectStatus1: ProjectStatus1?
    private(set) var projectStatus2: ProjectStatus2?
    private(set) var chargeState = ChargeState()
    private(set) var bleVersion: String?
    private(set) var operatingHours: Int?
    private(set) var operatingMinutes: Int?
    /// Raw payloads for diagnostics.
    private(set) var rawValues: [CraftyCharacteristic: Data] = [:]

    // MARK: Derived
    var isConnected: Bool { connectionState == .connected }
    var isHeating: Bool { projectStatus1?.isHeating ?? false }
    var isReady: Bool { (projectStatus1?.isReady ?? false) || (projectStatus2?.targetReached ?? false) }
    var mode: OperatingMode { projectStatus1.map(OperatingMode.init) ?? .normal }

    private let transport: CraftyTransport
    @ObservationIgnored private var started = false

    init(transport: CraftyTransport) {
        self.transport = transport
        transport.onEvent = { [weak self] event in self?.handle(event) }
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true
        transport.start()
    }

    func reconnect() { transport.reconnect() }
    func disconnect() { transport.disconnect() }

    /// Forgets the remembered device and starts scanning for any Crafty.
    func searchNewDevice() {
        transport.forgetDevice()
        deviceName = nil
        transport.start()
    }

    // MARK: Commands

    func setHeater(_ on: Bool) {
        send(on ? .heaterOn : .heaterOff)
    }

    @ObservationIgnored private var targetDebounce: Task<Void, Never>?

    /// Updates the displayed target immediately; the write is debounced so rapid taps/drags
    /// produce one write sequence.
    func setTargetTemperature(_ celsius: Int, debounce: Duration = .milliseconds(300)) {
        guard isConnected else { lastError = TransportError.notConnected.localizedDescription; return }
        let clamped = CraftyProtocol.clampTarget(celsius)
        targetTemperature = clamped  // optimistic
        targetDebounce?.cancel()
        targetDebounce = Task { [weak self] in
            try? await Task.sleep(for: debounce)
            guard let self, !Task.isCancelled else { return }
            if let boost = self.boostOffset, let adjusted = CraftyProtocol.clampBoost(boost, target: clamped) {
                self.boostOffset = adjusted
            }
            self.send(.setTarget(clamped, currentBoost: self.boostOffset))
        }
    }

    func adjustTarget(by delta: Int) {
        guard let t = targetTemperature else { return }
        setTargetTemperature(t + delta)
    }

    func clearError() { lastError = nil }

    // MARK: Internals

    @ObservationIgnored private var writeChain: Task<Void, Never>?

    /// Serializes all writes so multi-step commands never interleave.
    private func send(_ command: CraftyCommand) {
        guard isConnected else { lastError = TransportError.notConnected.localizedDescription; return }
        let previous = writeChain
        writeChain = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            do {
                for write in command.writes {
                    try await self.transport.write(write)
                }
            } catch {
                self.lastError = error.localizedDescription
            }
        }
    }

    private func handle(_ event: TransportEvent) {
        switch event {
        case .state(let s):
            connectionState = s
        case .deviceName(let n):
            deviceName = n
        case .ready:
            lastError = nil
            Task { await readInitialValues() }
        case .value(let c, let data):
            apply(c, data)
        }
    }

    private func readInitialValues() async {
        for c in CraftyCharacteristic.readOnConnect {
            guard isConnected else { return }
            if let data = try? await transport.read(c) {
                apply(c, data)
            }
        }
    }

    func apply(_ c: CraftyCharacteristic, _ data: Data) {
        rawValues[c] = data
        switch c {
        case .currentTemperature:
            currentTemperature = CraftyProtocol.decodeTemperature(data)
        case .targetTemperature:
            if let t = CraftyProtocol.decodeTemperature(data) { targetTemperature = Int(t.rounded()) }
        case .boostOffset:
            if let b = CraftyProtocol.decodeTemperature(data) { boostOffset = Int(b.rounded()) }
        case .battery:
            battery = CraftyProtocol.decodeBattery(data)
        case .ledBrightness:
            ledBrightness = CraftyProtocol.decodeUInt16(data).map(Int.init)
        case .statusRegister:
            if let s = StatusRegister(data: data) {
                // Keep a serial number from a long read when a short notify arrives.
                statusRegister = StatusRegister(serialNumber: s.serialNumber ?? statusRegister?.serialNumber, raw: s.raw)
            }
        case .autoOffTime:
            autoOffTime = CraftyProtocol.decodeUInt16(data).map(Int.init)
        case .autoOffCountdown:
            autoOffCountdown = CraftyProtocol.decodeUInt16(data).map(Int.init)
        case .bleVersion:
            bleVersion = CraftyProtocol.decodeString(data)
        case .batteryStatus1:
            chargeState.batteryStatus1 = CraftyProtocol.decodeUInt16(data)
        case .batteryStatus2:
            chargeState.batteryStatus2 = CraftyProtocol.decodeUInt16(data)
        case .powerStatus:
            chargeState.powerStatus = CraftyProtocol.decodeUInt16(data)
        case .projectStatus1:
            projectStatus1 = ProjectStatus1(data: data)
        case .projectStatus2:
            projectStatus2 = ProjectStatus2(data: data)
        case .operatingHours:
            operatingHours = CraftyProtocol.decodeUInt16(data).map(Int.init)
        case .operatingMinutes:
            operatingMinutes = CraftyProtocol.decodeUInt16(data).map(Int.init)
        case .heaterOn, .heaterOff, .securityCode:
            break
        }
    }
}
