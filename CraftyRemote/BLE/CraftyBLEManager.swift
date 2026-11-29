import CoreBluetooth
import Foundation

/// CoreBluetooth implementation of `CraftyTransport`. All callbacks run on the main queue.
@MainActor
final class CraftyBLEManager: NSObject, CraftyTransport {

    var onEvent: (@MainActor (TransportEvent) -> Void)?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var characteristics: [CraftyCharacteristic: CBCharacteristic] = [:]
    private var pendingServices = 0
    private var wantsConnection = false

    private static let savedPeripheralKey = "lastPeripheralID"
    private static let backoff: [Duration] = [.seconds(2), .seconds(5), .seconds(10)]
    private static let notFoundAfter: Duration = .seconds(15)
    private var reconnectAttempt = 0
    private var reconnectTask: Task<Void, Never>?
    private var notFoundTask: Task<Void, Never>?

    private var savedPeripheralID: UUID? {
        get { UserDefaults.standard.string(forKey: Self.savedPeripheralKey).flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: Self.savedPeripheralKey) }
    }

    private struct Waiter<T> {
        let id: UUID
        let continuation: CheckedContinuation<T, Error>
    }
    private var readWaiters: [CraftyCharacteristic: [Waiter<Data>]] = [:]
    private var writeWaiters: [CraftyCharacteristic: [Waiter<Void>]] = [:]

    private(set) var state: ConnectionState = .idle {
        didSet { if state != oldValue { onEvent?(.state(state)) } }
    }

    // MARK: Public API

    func start() {
        wantsConnection = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        } else {
            beginConnecting()
        }
    }

    func reconnect() {
        wantsConnection = true
        reconnectTask?.cancel()
        reconnectAttempt = 0
        beginConnecting()
    }

    func disconnect() {
        wantsConnection = false
        reconnectTask?.cancel()
        notFoundTask?.cancel()
        central?.stopScan()
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
    }

    func forgetDevice() {
        disconnect()
        savedPeripheralID = nil
        peripheral = nil
        state = .idle
    }

    func read(_ characteristic: CraftyCharacteristic) async throws -> Data {
        guard let peripheral, peripheral.state == .connected else { throw TransportError.notConnected }
        guard let cb = characteristics[characteristic] else { throw TransportError.characteristicMissing(characteristic) }
        let id = UUID()
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            readWaiters[characteristic, default: []].append(Waiter(id: id, continuation: cont))
            peripheral.readValue(for: cb)
            scheduleTimeout { [weak self] in
                self?.completeRead(characteristic, id: id, with: .failure(TransportError.timeout))
            }
        }
    }

    func write(_ write: CraftyWrite) async throws {
        let characteristic = write.characteristic
        guard characteristic.isWritable else { throw TransportError.notWritable(characteristic) }
        guard let peripheral, peripheral.state == .connected else { throw TransportError.notConnected }
        guard let cb = characteristics[characteristic] else { throw TransportError.characteristicMissing(characteristic) }

        if cb.properties.contains(.write) {
            let id = UUID()
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                writeWaiters[characteristic, default: []].append(Waiter(id: id, continuation: cont))
                peripheral.writeValue(write.data, for: cb, type: .withResponse)
                scheduleTimeout { [weak self] in
                    self?.completeWrite(characteristic, id: id, with: .failure(TransportError.timeout))
                }
            }
        } else {
            peripheral.writeValue(write.data, for: cb, type: .withoutResponse)
        }
    }

    // MARK: Waiters

    private func scheduleTimeout(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            action()
        }
    }

    /// Resumes the waiter with `id`, or the oldest one if `id` is nil. Unknown ids are ignored.
    private func completeRead(_ c: CraftyCharacteristic, id: UUID? = nil, with result: Result<Data, Error>) {
        guard var list = readWaiters[c] else { return }
        let index: Int?
        if let id { index = list.firstIndex { $0.id == id } } else { index = list.isEmpty ? nil : 0 }
        guard let index else { return }
        let waiter = list.remove(at: index)
        readWaiters[c] = list
        waiter.continuation.resume(with: result)
    }

    private func completeWrite(_ c: CraftyCharacteristic, id: UUID? = nil, with result: Result<Void, Error>) {
        guard var list = writeWaiters[c] else { return }
        let index: Int?
        if let id { index = list.firstIndex { $0.id == id } } else { index = list.isEmpty ? nil : 0 }
        guard let index else { return }
        let waiter = list.remove(at: index)
        writeWaiters[c] = list
        waiter.continuation.resume(with: result)
    }

    private func failAllWaiters() {
        let reads = readWaiters.values.flatMap { $0 }
        let writes = writeWaiters.values.flatMap { $0 }
        readWaiters.removeAll()
        writeWaiters.removeAll()
        reads.forEach { $0.continuation.resume(throwing: TransportError.notConnected) }
        writes.forEach { $0.continuation.resume(throwing: TransportError.notConnected) }
    }

    // MARK: Connection

    private func beginConnecting() {
        guard let central, wantsConnection else { return }
        guard central.state == .poweredOn else { updateStateFromCentral(); return }
        if peripheral?.state == .connected { return }
        reconnectTask?.cancel()

        if peripheral == nil, let id = savedPeripheralID {
            peripheral = central.retrievePeripherals(withIdentifiers: [id]).first
        }
        if let peripheral {
            // Known device: iOS keeps this connect request pending until the device is in range.
            state = .connecting
            central.connect(peripheral)
        } else {
            state = .scanning
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        }
        armNotFoundTimer()
    }

    /// Scanning/pending connect continues; the UI just switches to the "not found" hint.
    private func armNotFoundTimer() {
        notFoundTask?.cancel()
        notFoundTask = Task { [weak self] in
            try? await Task.sleep(for: CraftyBLEManager.notFoundAfter)
            guard let self, !Task.isCancelled else { return }
            if self.state == .scanning || self.state == .connecting { self.state = .notFound }
        }
    }

    private func scheduleReconnect() {
        let delay = Self.backoff[min(reconnectAttempt, Self.backoff.count - 1)]
        reconnectAttempt += 1
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled else { return }
            self.beginConnecting()
        }
    }

    private func updateStateFromCentral() {
        guard let central else { return }
        switch central.state {
        case .poweredOff: state = .bluetoothOff
        case .unauthorized: state = .unauthorized
        case .unsupported: state = .unsupported
        case .poweredOn:
            if state == .bluetoothOff || state == .unauthorized || state == .unsupported { state = .idle }
        default: break
        }
    }

    fileprivate func handleStateUpdate() {
        updateStateFromCentral()
        if central?.state == .poweredOn {
            beginConnecting()
        } else if peripheral != nil {
            failAllWaiters()
            characteristics.removeAll()
        }
    }

    fileprivate func handleDiscovered(_ p: CBPeripheral, advertisedName: String?) {
        let name = (advertisedName ?? p.name ?? "").uppercased()
        guard name.hasPrefix(CraftyProtocol.deviceNamePrefix), let central else { return }
        if let peripheral, peripheral.identifier != p.identifier { return }
        central.stopScan()
        peripheral = p
        state = .connecting
        central.connect(p)
    }

    fileprivate func handleConnected(_ p: CBPeripheral) {
        guard p.identifier == peripheral?.identifier else { return }
        notFoundTask?.cancel()
        reconnectTask?.cancel()
        reconnectAttempt = 0
        savedPeripheralID = p.identifier
        characteristics.removeAll()
        p.delegate = self
        if let name = p.name { onEvent?(.deviceName(name)) }
        p.discoverServices(nil)
    }

    fileprivate func handleDisconnected(_ p: CBPeripheral) {
        // Ignore late callbacks for a peripheral we already dropped (e.g. after "forget device").
        guard p.identifier == peripheral?.identifier else { return }
        failAllWaiters()
        characteristics.removeAll()
        notFoundTask?.cancel()
        state = .disconnected
        if wantsConnection { scheduleReconnect() }
    }

    // MARK: Discovery

    fileprivate func handleServices(_ p: CBPeripheral) {
        let services = p.services ?? []
        pendingServices = services.count
        if services.isEmpty { finishDiscovery(p) }
        for s in services { p.discoverCharacteristics(nil, for: s) }
    }

    fileprivate func handleCharacteristics(_ p: CBPeripheral, service: CBService) {
        // Search by UUID across all services: sources disagree on the service mapping.
        for cb in service.characteristics ?? [] {
            if let c = CraftyCharacteristic(uuidString: cb.uuid.uuidString) {
                characteristics[c] = cb
            }
        }
        pendingServices -= 1
        if pendingServices == 0 { finishDiscovery(p) }
    }

    private func finishDiscovery(_ p: CBPeripheral) {
        for c in CraftyCharacteristic.notifyOnConnect {
            if let cb = characteristics[c], cb.properties.contains(.notify) || cb.properties.contains(.indicate) {
                p.setNotifyValue(true, for: cb)
            }
        }
        state = .connected
        onEvent?(.ready)
    }

    // MARK: Values

    fileprivate func handleValue(_ cb: CBCharacteristic, error: Error?) {
        guard let c = CraftyCharacteristic(uuidString: cb.uuid.uuidString) else { return }
        if let error {
            completeRead(c, with: .failure(error))
            return
        }
        let data = cb.value ?? Data()
        completeRead(c, with: .success(data))
        onEvent?(.value(c, data))
    }

    fileprivate func handleWrite(_ cb: CBCharacteristic, error: Error?) {
        guard let c = CraftyCharacteristic(uuidString: cb.uuid.uuidString) else { return }
        if let error {
            completeWrite(c, with: .failure(error))
        } else {
            completeWrite(c, with: .success(()))
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension CraftyBLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated { self.handleStateUpdate() }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        MainActor.assumeIsolated { self.handleDiscovered(peripheral, advertisedName: advName) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated { self.handleConnected(peripheral) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { self.handleDisconnected(peripheral) }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated { self.handleDisconnected(peripheral) }
    }
}

// MARK: - CBPeripheralDelegate

extension CraftyBLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated { self.handleServices(peripheral) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated { self.handleCharacteristics(peripheral, service: service) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated { self.handleValue(characteristic, error: error) }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated { self.handleWrite(characteristic, error: error) }
    }
}
