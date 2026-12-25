import Testing
import Foundation
import RideCore
@testable import SensorKit

struct DecodeTests {
    @Test func heartRateFormats() {
        #expect(Decode.heartRate(Data([0x06, 146])) == Reading(heartRate: 146, contact: true))
        #expect(Decode.heartRate(Data([0x04, 146])).contact == false)
        #expect(Decode.heartRate(Data([0x01, 0x2C, 0x01])).heartRate == 300)
        #expect(Decode.heartRate(Data([0x00, 0])).heartRate == nil)
        #expect(Decode.heartRate(Data([0x01, 0x92])).heartRate == nil) // Cut short.
    }
    @Test func powerWithBalanceTorqueAndCrank() {
        var c = RevolutionCounter()
        func packet(_ revs: UInt16, _ t: UInt16) -> Data { Data([0x27, 0x00, 0xFA, 0x00, 104, 0, 0, UInt8(revs & 255), UInt8(revs >> 8), UInt8(t & 255), UInt8(t >> 8)]) }
        #expect(Decode.power(packet(65535, 65000), crank: &c, now: 0).cadence == nil)
        // Both counters wrap in between: 2 revolutions in 1365 ticks of 1/1024 s = 90 rpm.
        let r = Decode.power(packet(1, UInt16((65000 + 1365) % 65536)), crank: &c, now: 1.3)
        #expect(r.power == 250); #expect(r.balance == 0.52); #expect(abs((r.cadence ?? 0) - 90.02) < 0.05)
    }
    @Test func cadenceFallsToZeroWhenPedallingStops() {
        var c = RevolutionCounter()
        _ = c.update(revs: 10, time: 0, revBits: 16, ticks: 1024, now: 0)
        #expect(c.update(revs: 11, time: 700, revBits: 16, ticks: 1024, now: 0.7) != 0)
        #expect(c.update(revs: 11, time: 700, revBits: 16, ticks: 1024, now: 2)! > 80)
        #expect(c.update(revs: 11, time: 700, revBits: 16, ticks: 1024, now: 3.5) == 0)
    }
    @Test func indoorBikeSkipsWhatItDoesNotNeed() {
        // Speed, average speed, cadence, distance, resistance, power, heart rate.
        let f: UInt16 = 1 << 1 | 1 << 2 | 1 << 4 | 1 << 5 | 1 << 6 | 1 << 9
        let d = Data([UInt8(f & 255), UInt8(f >> 8), 0x54, 0x0D, 1, 1, 176, 0, 9, 9, 9, 5, 0, 168, 0, 146])
        #expect(Decode.indoorBike(d) == Reading(power: 168, cadence: 88, heartRate: 146, speedKph: 34.12))
        #expect(Decode.indoorBike(Data(d.dropLast(4))) == Reading())
    }
    @Test func tacxMessagesAreChecked() {
        var m: [UInt8] = [0xA4, 9, 0x4E, 5, 0x19, 1, 90, 0, 0, 0xC8, 0x00, 0x30]; m.append(m.reduce(0, ^))
        #expect(Decode.fec(Data(m)) == Reading(power: 200, cadence: 90))
        m[9] = 0xC9; #expect(Decode.fec(Data(m)) == Reading())
    }
    @Test func randomBytesNeverCrash() {
        var g = SplitMix64(seed: 7)
        for _ in 0..<20_000 {
            let d = Data((0..<Int.random(in: 0...24, using: &g)).map { _ in UInt8.random(in: 0...255, using: &g) })
            var a = RevolutionCounter(), b = RevolutionCounter(), z = ZwiftControllerDecoder()
            _ = Decode.heartRate(d); _ = Decode.power(d, crank: &a, now: 0); _ = Decode.speedCadence(d, wheel: &b, crank: &a, now: 0); _ = Decode.indoorBike(d); _ = Decode.fec(d); _ = z.pressed(d)
            var buffer = d; _ = DirectConnectFrame.drain(&buffer)
        }
    }
    @Test func ftmsBytes() {
        let t = FTMSTrainer()
        #expect([UInt8](t.encode(.erg(watts: 165.4))[0].data) == [0x05, 165, 0])
        #expect([UInt8](t.encode(.simulation(grade: -0.02, crr: 0.004, windCoefficient: 0.51))[0].data) == [0x11, 0, 0, 0x38, 0xFF, 40, 51])
    }
    @Test func directConnectFraming() {
        let a = DirectConnectFrame.encode(.write, sequence: 3, body: DirectConnectFrame.bytes("2ad9") + Data([5, 165, 0]))
        #expect([UInt8](a.prefix(6)) == [1, 4, 3, 0, 0, 19])
        var buffer = a + a.prefix(9)
        let m = DirectConnectFrame.drain(&buffer)
        #expect(m.count == 1); #expect(buffer.count == 9); #expect(DirectConnectFrame.uuid(m[0].body.prefix(16)) == "2ad9")
        buffer.append(a.dropFirst(9)); #expect(DirectConnectFrame.drain(&buffer) == m); #expect(buffer.isEmpty)
        #expect(DirectConnectFrame.uuid(DirectConnectFrame.bytes(GATT.wahooControl)) == GATT.wahooControl)
    }
    @Test func rideControllerButtonsFireOncePerPress() {
        var z = ZwiftControllerDecoder()
        let up = Data([0x23, 0x08, 0xFF, 0xDF, 0xFF, 0xFF, 0x0F]), none = Data([0x23, 0x08, 0xFF, 0xFF, 0xFF, 0xFF, 0x0F])
        #expect(z.pressed(none).isEmpty); #expect(z.pressed(up) == [.shiftUp]); #expect(z.pressed(up).isEmpty)
        #expect(z.pressed(none).isEmpty); #expect(z.pressed(up) == [.shiftUp])
    }
}
