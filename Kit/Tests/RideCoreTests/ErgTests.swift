import Testing
import Foundation
@testable import RideCore

@Suite struct ErgTests {
    /// The complaint: ERG at 150 W would not come back without pushing 200 to 300 W.
    @Test(arguments: [5.0, 40, 90, 150, 400])
    func reengagesAtAnyPower(ridden: Double) {
        var e = ErgController(); e.engage()
        var out: [Double] = []
        for _ in 0..<100 { out.append(e.update(target: 150, cadence: 80, power: ridden, dt: 0.1)!) }
        #expect(out[0] < 75, "first stroke must be light")
        #expect(abs(out.last! - 150) < 0.5)
        #expect(out.max()! <= 150.001, "must never ask for more than the target")
        #expect(zip(out, out.dropFirst()).allSatisfy { $1 >= $0 - 1e-9 }, "load only climbs")
        #expect(out.firstIndex { $0 > 149 }! < 62, "back at target in about six seconds")
    }

    @Test func lowPowerIsEnoughWithoutCadenceSensor() {
        var e = ErgController(); e.engage()
        for _ in 0..<80 { _ = e.update(target: 150, cadence: nil, power: 30, dt: 0.1) }
        #expect(abs(e.output - 150) < 0.5)
    }

    @Test func stoppingDropsTheLoadAtOnce() {
        var e = ErgController(); e.engage()
        for _ in 0..<200 { _ = e.update(target: 250, cadence: 88, power: 250, dt: 0.1) }
        #expect(e.phase == .holding)
        #expect(e.update(target: 250, cadence: 0, power: 0, dt: 0.1)! <= 90)
        #expect(e.phase == .waiting)
    }

    /// A rider who can hold a fixed torque and no more. Plain ERG stalls them.
    @Test func spiralOfDeathIsBroken() {
        func ride(protected: Bool) -> Double {
            var e = ErgController(); e.engage()
            var cad = 90.0
            for i in 0..<1200 {
                let t = Double(i) * 0.1
                let ask = protected ? e.update(target: 260, cadence: cad, power: 260, dt: 0.1)! : 260
                // Strong enough for 28.5 N·m, except for a five second lapse.
                let strength = (60..<65).contains(t) ? 20.0 : 28.5
                let torque = ask / (max(cad, 5) * 2 * .pi / 60)
                cad = min(92, max(0, cad + (strength - torque) * 0.1 * 2.2))
            }
            return cad
        }
        #expect(ride(protected: false) < 20, "model check: plain ERG stalls")
        #expect(ride(protected: true) > 80, "protected ERG lets the rider spin back up")
    }

    @Test func choosingALowCadenceKeepsFullPower() {
        var e = ErgController(); e.engage()
        var cad = 90.0
        for i in 0..<900 { if i > 300 { cad = max(62, cad - 0.8) }; _ = e.update(target: 200, cadence: cad, power: 200, dt: 0.1) }
        #expect(abs(e.output - 200) < 3)
    }

    @Test func heartRateGovernorHoldsZoneTwo() {
        // Simple physiology: steady heart rate follows power, with a 40 s lag and drift.
        for (gain, ftp) in [(0.52, 174.0), (0.40, 174), (0.62, 250)] {
            var g = HeartRateGovernor(startWatts: ftp * 0.62, ftp: ftp)
            var hr = 95.0, inside = 0, total = 0, peak = 0.0
            for s in 0..<3600 {
                let w = g.update(bpm: hr, low: 139, high: 153, dt: 1)
                let steady = 62 + gain * w * 174 / ftp * 1.3 + Double(s) / 3600 * 6
                hr += (steady - hr) / 40
                peak = max(peak, hr)
                if s > 900 { total += 1; if (139...153).contains(hr) { inside += 1 } }
            }
            let reachable = 62 + gain * ftp * 1.05 * 174 / ftp * 1.3 > 142
            if reachable { #expect(Double(inside) / Double(total) > 0.9) }
            #expect(peak < 160)
        }
    }

    @Test func autoShifterFindsAComfortableCadence() {
        var s = AutoShifter(); var g = VirtualGears()
        // Rider holds 160 W; cadence follows from the gear on a 4 % climb and on the flat.
        let p = RidePhysics(riderKg: 78, heightCm: 178, bikeKg: 8)
        for grade in [0.0, 0.04, 0.08, -0.01] {
            var cad = 85.0
            for _ in 0..<600 {
                let v = p.steadySpeed(power: 160, grade: grade)
                cad += (v / (g.ratio * 2.1) * 60 - cad) * 0.1
                g.shift(s.update(cadence: cad, dt: 0.1))
            }
            if g.index > 0, g.index < 23 { #expect(abs(cad - 85) < 12, "grade \(grade)") }
        }
    }

    @Test func powerMatchClosesTheGap() {
        var m = PowerMatch(), ask = 200.0
        for _ in 0..<120 { ask = m.setpoint(target: 200, meter: ask * 0.95, dt: 1) }
        #expect(abs(ask * 0.95 - 200) < 1.5)
    }
}
