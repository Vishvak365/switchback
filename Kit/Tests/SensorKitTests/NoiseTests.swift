import Testing
import Foundation
import RideCore
@testable import SensorKit

/// Radios deliver rubbish now and then. It may cost a reading, never a ride.
@Suite @MainActor struct NoiseTests {
    final class Babbler: GATTLink { let id = "b", name = "Babbler", isWireless = true; var onReady: (([String: Set<String>]) -> Void)?, onValue: ((String, Data) -> Void)?, onDisconnect: ((String?) -> Void)?; func connect() {}; func disconnect() {}; func write(_ d: Data, to c: String, withResponse: Bool) {} }
    @Test func anyBytesFromAnySensor() {
        var g = SplitMix64(seed: 21), now = 0.0; func noise(_ n: Int) -> Data { Data((0..<n).map { _ in UInt8(truncatingIfNeeded: g.next()) }) }
        let all = [GATT.heartRateMeasurement, GATT.powerMeasurement, GATT.cscMeasurement, GATT.indoorBikeData, GATT.tacxNotify, GATT.batteryLevel, GATT.zwiftAsync, GATT.machineControlPoint, GATT.machineStatus, GATT.wahooControl, "x"]
        for main in [GATT.fitnessMachine, GATT.wahooControl, GATT.tacxFEC] { let b = Babbler(), hub = SensorHub(profile: .init(), clock: { now }); hub.discovered(b, abilities: [.trainer]); hub.connect(b.id)
            for i in 0..<20_000 { now += 0.02; if i % 900 == 0 { b.onReady?([main: Set(all + [GATT.tacxWrite]), GATT.heartRate: [GATT.heartRateMeasurement], GATT.cyclingPower: [GATT.powerMeasurement], GATT.zwiftController: [GATT.zwiftAsync, GATT.zwiftWrite]]) }; if i % 1700 == 0 { b.onDisconnect?(nil) }
                b.onValue?(all[Int(g.next() % UInt64(all.count))], noise(Int(g.next() % 24))); hub.tick(); let f = hub.frame().sound; #expect(f.power?.isFinite ?? true); for w in [Double.nan, .infinity, 1e300, -5, 200] where i % 50 == 0 { hub.send(.erg(watts: w), urgent: true); hub.send(.simulation(grade: w, crr: w, windCoefficient: w), urgent: true) } } }
    }
    @Test func anyBytesFromTheNetwork() {
        var g = SplitMix64(seed: 5); for _ in 0..<4000 { var d = Data((0..<Int(g.next() % 200)).map { _ in UInt8(truncatingIfNeeded: g.next()) }); if g.next() % 2 == 0, d.count > 5 { d[4] = 0; d[5] &= 31 }; for m in DirectConnectFrame.drain(&d) { _ = DirectConnectFrame.uuid(m.body.prefix(16)) }; _ = ZwiftControllerDecoder.fields([UInt8](d)) }
        // A length that does not fit in an integer, in a packet long enough to get past a lazy check.
        #expect(ZwiftControllerDecoder.fields([0x0A] + [UInt8](repeating: 0xFF, count: 9) + [0x01] + [UInt8](repeating: 0, count: 5000)).isEmpty); #expect(DirectConnectFrame.encode(.write, sequence: 1, body: Data(count: 70_000)).count == 70_006); #expect(DirectConnectFrame.bytes("").isEmpty)
    }
}
