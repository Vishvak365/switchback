import Testing
import Foundation
@testable import RideCore

/// Expected speeds are solved by hand from P x eta = v (Crr m g cos + m g sin + 1/2 rho CdA v^2),
/// the validated road-cycling power equation (Martin et al., 1998).
@Suite struct PhysicsTests {
    let p = RidePhysics(riderKg: 75, heightCm: 178, bikeKg: 8)

    @Test func dragAreaAnchor() { #expect(abs(p.cda - 0.32) < 1e-9) }

    @Test(arguments: [(100.0, 0.0), (200, 0), (300, 0), (200, 0.05), (250, 0.08), (300, 0.10), (150, -0.01)])
    func settlesWherePowerBalances(watts: Double, grade: Double) {
        var v = 5.0
        for _ in 0..<6000 { v = p.step(speed: v, power: watts, grade: grade, dt: 0.1) }
        let th = atan(grade)
        let needed = v * (0.004 * 83 * 9.80665 * cos(th) + 83 * 9.80665 * sin(th) + 0.5 * 1.2 * 0.32 * v * v)
        #expect(abs(needed - watts * 0.975) < 0.5)
        #expect(abs(v - p.steadySpeed(power: watts, grade: grade)) < 0.01)
    }

    @Test func knownSpeeds() {
        // 200 W flat on the hoods is about 34 km/h; 250 W up 8 % is about 12.6 km/h.
        #expect(abs(p.steadySpeed(power: 200, grade: 0) * 3.6 - 33.8) < 0.8)
        #expect(abs(p.steadySpeed(power: 250, grade: 0.08) * 3.6 - 12.5) < 0.5)
    }

    @Test func coastDownMatchesIntegral() {
        // From 10 m/s on the flat the initial deceleration is F / (m + wheels).
        let v = p.step(speed: 10, power: 0, grade: 0, dt: 0.05)
        let f = 0.5 * 1.2 * 0.32 * 100 + 0.004 * 83 * 9.80665
        #expect(abs((10 - v) / 0.05 - f / 84.1) < 0.002)
    }

    @Test func freeRollTerminalVelocity() {
        var v = 1.0
        for _ in 0..<20000 { v = p.step(speed: v, power: 0, grade: -0.06, dt: 0.05) }
        let th = atan(-0.06)
        let expected = ((-83 * 9.80665 * sin(th) - 0.004 * 83 * 9.80665 * cos(th)) / (0.5 * 1.2 * 0.32)).squareRoot()
        #expect(abs(v - expected) < 0.02)
    }

    @Test func frameRateDoesNotChangeTheRide() {
        func run(_ hz: Double) -> Double { var v = 0.0, d = 0.0; for _ in 0..<Int(120 * hz) { v = p.step(speed: v, power: 220, grade: 0.02, dt: 1 / hz); d += v / hz }; return d }
        #expect(abs(run(120) - run(30)) / run(120) < 0.005)
    }

    @Test func draftSavesAboutAThird() {
        #expect(Drafting.factor(ahead: []) == 1)
        let one = Drafting.factor(ahead: [(2, 0)])
        #expect(abs(one - 0.70) < 0.001)
        #expect(Drafting.factor(ahead: [(2, 0), (4, 0)]) < one)
        #expect(Drafting.factor(ahead: [(2, 3)]) == 1)
        #expect(Drafting.factor(ahead: [(-2, 0)]) == 1)
        // At 40 km/h, sitting in should save 20 to 30 % of total power.
        let v = 40 / 3.6
        let solo = p.resistance(speed: v, grade: 0), in_ = p.resistance(speed: v, grade: 0, draft: one)
        #expect((0.20...0.32).contains(1 - in_ / solo))
    }

    @Test func virtualGearsGiveTheRightPedalForce() {
        var g = VirtualGears()
        for i in [3, 11, 20] {
            g.index = i
            let grade = g.trainerGrade(roadGrade: 0.03, cadence: 85, physics: p)
            let rps = 85.0 / 60, trainerV = rps * g.physicalRatio * 2.1, roadV = rps * g.ratio * 2.1
            let trainerPower = p.resistance(speed: trainerV, grade: grade) * trainerV
            let roadPower = p.resistance(speed: roadV, grade: 0.03) * roadV
            // Same cadence and same power means the same force on the pedals.
            if grade > -0.19, grade < 0.24 { #expect(abs(trainerPower - roadPower) / roadPower < 0.01) }
        }
        #expect(g.trainerGrade(roadGrade: 0, cadence: 85, physics: p) > { g.index = 5; return g.trainerGrade(roadGrade: 0, cadence: 85, physics: p) }())
    }
}
