import Foundation
import CoreBluetooth

@MainActor final class BluetoothLink: NSObject, GATTLink, @preconcurrency CBPeripheralDelegate {
    let peripheral: CBPeripheral
    weak var central: CBCentralManager?
    let id: String
    var name: String
    let isWireless = true
    var onReady: (([String: Set<String>]) -> Void)?
    var onValue: ((String, Data) -> Void)?
    var onDisconnect: ((String?) -> Void)?
    private var characteristics: [String: CBCharacteristic] = [:]
    private var found: [String: Set<String>] = [:], waiting = 0

    init(_ p: CBPeripheral, name: String, central: CBCentralManager) {
        peripheral = p; id = p.identifier.uuidString; self.name = name; self.central = central
        super.init(); p.delegate = self
    }
    func connect() { characteristics = [:]; found = [:]; central?.connect(peripheral) }
    func disconnect() { central?.cancelPeripheralConnection(peripheral) }
    func write(_ data: Data, to ch: String, withResponse: Bool) {
        guard let c = characteristics[ch] else { return }
        let canRespond = c.properties.contains(.write), canSkip = c.properties.contains(.writeWithoutResponse)
        peripheral.writeValue(data, for: c, type: (withResponse && canRespond) || !canSkip ? .withResponse : .withoutResponse)
    }
    func didConnect() { peripheral.discoverServices(nil) }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        let s = p.services ?? []; waiting = s.count
        if s.isEmpty { onReady?([:]) }
        s.forEach { p.discoverCharacteristics(nil, for: $0) }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        let sid = GATT.normalize(s.uuid.uuidString)
        for c in s.characteristics ?? [] {
            let cid = GATT.normalize(c.uuid.uuidString)
            characteristics[cid] = c; found[sid, default: []].insert(cid)
            if c.properties.contains(.notify) || c.properties.contains(.indicate) { p.setNotifyValue(true, for: c) }
            if cid == GATT.batteryLevel || cid == GATT.machineFeature { p.readValue(for: c) }
        }
        waiting -= 1
        if waiting == 0 { onReady?(found) }
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        if let v = c.value, error == nil { onValue?(GATT.normalize(c.uuid.uuidString), v) }
    }
}
