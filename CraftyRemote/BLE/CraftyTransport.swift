import Foundation

/// Connection lifecycle as seen by the UI.
enum ConnectionState: Equatable, Sendable {
    case bluetoothOff
    case unauthorized
    case unsupported
    case idle
    case scanning
    case connecting
    case connected
    case disconnected
    /// Still searching in the background, but nothing found for a while.
    case notFound
}

enum TransportEvent {
    case state(ConnectionState)
    case deviceName(String)
    /// All services and characteristics discovered, notifications requested.
    case ready
    case value(CraftyCharacteristic, Data)
}

enum TransportError: Error, LocalizedError {
    case notConnected
    case characteristicMissing(CraftyCharacteristic)
    case notWritable(CraftyCharacteristic)
    case timeout
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Nicht verbunden."
        case .characteristicMissing(let c): return "Characteristic \(c.uuidString) nicht gefunden."
        case .notWritable(let c): return "Characteristic \(c.uuidString) ist nicht als schreibbar freigegeben."
        case .timeout: return "Zeitüberschreitung."
        case .failed(let msg): return msg
        }
    }
}

/// Abstraction over the real BLE stack and the mock device.
@MainActor
protocol CraftyTransport: AnyObject {
    var onEvent: (@MainActor (TransportEvent) -> Void)? { get set }
    func start()
    func reconnect()
    func disconnect()
    /// Drops the remembered peripheral so the next start scans for any Crafty.
    func forgetDevice()
    func read(_ characteristic: CraftyCharacteristic) async throws -> Data
    /// Implementations must reject characteristics where `isWritable == false`.
    func write(_ write: CraftyWrite) async throws
}
