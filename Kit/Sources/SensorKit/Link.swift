import Foundation

/// A connected device that exposes GATT-style characteristics. Bluetooth peripherals
/// and Wi-Fi trainers both look like this to the rest of the app.
@MainActor public protocol GATTLink: AnyObject {
    var id: String { get }
    var name: String { get }
    var isWireless: Bool { get }
    var onReady: (([String: Set<String>]) -> Void)? { get set }
    var onValue: ((String, Data) -> Void)? { get set }
    var onDisconnect: ((String?) -> Void)? { get set }
    func connect()
    func disconnect()
    func write(_ data: Data, to characteristic: String, withResponse: Bool)
}
