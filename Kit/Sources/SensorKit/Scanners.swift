import Foundation
import CoreBluetooth
import Network

/// Finds Bluetooth sensors and brings remembered ones back without scanning.
@MainActor public final class BluetoothScanner: NSObject, @preconcurrency CBCentralManagerDelegate {
    private let hub: SensorHub
    private var central: CBCentralManager!
    private var links: [UUID: BluetoothLink] = [:]
    /// Scan only while the pairing screen is open or something is missing: scanning
    /// takes radio time away from the sensors already in use.
    public var isScanning = false { didSet { if isScanning != oldValue { update() } } }

    /// Creating this asks for Bluetooth permission, so do it when the rider wants sensors.
    public init(hub: SensorHub) { self.hub = hub; super.init(); central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true]) }

    private func link(_ p: CBPeripheral, name: String?) -> BluetoothLink {
        if let l = links[p.identifier] { return l }
        let l = BluetoothLink(p, name: name ?? p.name ?? "Sensor", central: central); links[p.identifier] = l; return l
    }
    private func update() {
        guard central.state == .poweredOn else { return }
        if isScanning { central.scanForPeripherals(withServices: GATT.scanServices.map(CBUUID.init(string:)), options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]) } else { central.stopScan() }
    }
    public func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            hub.radioProblem = nil
            for p in c.retrievePeripherals(withIdentifiers: hub.memory.devices.keys.compactMap(UUID.init(uuidString:))) {
                hub.discovered(link(p, name: hub.memory.devices[p.identifier.uuidString]), abilities: [])
            }
            update()
        case .poweredOff:
            hub.radioProblem = "Bluetooth is off. Turn it on to use your sensors."
            links.values.forEach { $0.onDisconnect?("off") }
        case .unauthorized: hub.radioProblem = "Switchback isn't allowed to use Bluetooth. You can change that in Settings, under Privacy & Security."
        case .unsupported: hub.radioProblem = "This device has no Bluetooth that sensors can use."
        default: break
        }
    }
    public func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        let s = Set((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []).map { GATT.normalize($0.uuidString) })
        var can: Set<SensorRole> = []
        if s.contains(GATT.fitnessMachine) || s.contains(GATT.tacxFEC) { can.formUnion([.trainer, .power]) }
        if s.contains(GATT.cyclingPower) { can.insert(.power) }
        if s.contains(GATT.speedCadence) { can.insert(.cadence) }
        if s.contains(GATT.heartRate) { can.insert(.heartRate) }
        if s.contains(GATT.zwiftController) || s.contains(GATT.zwiftRide) { can.insert(.controller) }
        hub.discovered(link(p, name: ad[CBAdvertisementDataLocalNameKey] as? String), abilities: can, rssi: rssi.intValue < 0 ? rssi.intValue : nil)
    }
    public func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { links[p.identifier]?.didConnect() }
    public func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { links[p.identifier]?.onDisconnect?(error?.localizedDescription) }
    public func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { links[p.identifier]?.onDisconnect?(error?.localizedDescription) }
}

/// Finds trainers on the local network that speak Direct Connect.
@MainActor public final class NetworkScanner {
    private let hub: SensorHub
    private var browser: NWBrowser?
    public init(hub: SensorHub) { self.hub = hub }
    public func start() {
        guard browser == nil else { return }
        let b = NWBrowser(for: .bonjour(type: "_wahoo-fitness-tnp._tcp", domain: nil), using: .tcp); browser = b
        b.browseResultsChangedHandler = { [weak self] found, _ in
            Task { @MainActor in
                for r in found { if case .service(let name, _, _, _) = r.endpoint { self?.hub.discovered(DirectConnectLink(name: name, endpoint: r.endpoint), abilities: [.trainer, .power, .cadence]) } }
            }
        }
        b.start(queue: .main)
    }
    public func stop() { browser?.cancel(); browser = nil }
}
