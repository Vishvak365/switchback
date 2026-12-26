import Foundation
import RideCore

/// Makes a body out of ride data. Everything you see the rider do follows from a number you made, or from the road.
public struct RiderMotion: Sendable {
    public struct Input: Sendable {
        /// Power as a share of FTP; heart rate as a share of reserve, if there is a strap.
        public var intensity: Double, cadence: Double, speed: Double, grade: Double, heart: Double?
        /// 1/m, positive to the right: the road here, and where the eyes are.
        public var bend = 0.0, bendAhead = 0.0, fatigue = 0.0
        public init(intensity: Double, cadence: Double, speed: Double, grade: Double, heart: Double? = nil, bend: Double = 0, bendAhead: Double = 0, fatigue: Double = 0) { self.intensity = intensity; self.cadence = cadence; self.speed = speed; self.grade = grade; self.heart = heart; self.bend = bend; self.bendAhead = bendAhead; self.fatigue = fatigue }
    }
    private enum Hands { case hoods, tops, drops, aero }
    private var stopped = 0.0, rest = 0.0, brake = 0.0, was = 0.0
    private var crank: Double, wheel = 0.0, breath = 0.0, effort = 0.4, coast = 0.0, stand = 0.0, tuck = 0.0, drops = 0.0, tops = 0.0, aero = 0.0, look = 0.0, lean = 0.0, steer = 0.0, nod = 0.0, heart = 0.35
    private var hands = Hands.hoods, handsFor = 0.0, surge = 0.0, standLeft = 0.0, sat = 0.0, drinkAt: Double?, waveAt: Double?, glanceAt = 30.0, glance = 0.0, glanceSide = 1.0, clock = 0.0, rng: UInt64
    /// `seed` gives each rider their own habits and pedal phase.
    /// Where the pedals are, in radians. For the ears.
    public var pedals: Double { crank }
    public init(seed: UInt64 = 1) { rng = seed &* 0x9E3779B97F4A7C15 | 1; crank = 0; crank = random() * 2 * .pi; breath = random(); glanceAt = 20 + 40 * random() }
    private mutating func random() -> Double { rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17; return Double(rng % 1_000_000) / 1_000_000 }
    /// The rider reaches for the bottle. The app calls this when it is time to drink, so the reminder is the rider doing it.
    public mutating func takeDrink() { if drinkAt == nil { drinkAt = 0 } }
    public mutating func waveHello() { if waveAt == nil, drinkAt == nil { waveAt = 0 } }
    public var isDrinking: Bool { drinkAt != nil }

    public mutating func step(_ i: Input, dt: Double, bike: BikeKind) {
        clock += dt; func near(_ v: inout Double, _ to: Double, _ tau: Double) { v += (to - v) * (1 - exp(-dt / tau)) }
        let turning = i.cadence > 8; near(&effort, min(max(i.intensity * 0.72, 0.08), 1.25), 0.8); near(&coast, turning ? 0 : 1, 0.25); near(&heart, i.heart ?? min(0.25 + 0.55 * i.intensity, 0.98), i.heart == nil ? 45 : 3)
        stopped = i.speed < 0.35 && !turning ? stopped + dt : 0; near(&rest, stopped > 0.8 ? 1 : 0, turning ? 0.18 : 0.38); let slowing = max(0, was - i.speed) / max(dt, 1e-4); was = i.speed; near(&brake, !turning && slowing > 0.45 && i.speed > 0.5 ? 1 : 0, 0.45)
        // Cranks follow the real cadence. When the legs stop they settle level, which is how people coast; through a bend the inside pedal comes up, and at a stop the right foot rests low.
        if turning { crank += i.cadence / 60 * 2 * .pi * dt } else { let phase: Double? = stopped > 0.8 ? 0 : abs(lean) > 0.20 && i.speed > 5 ? (lean > 0 ? .pi : 0) : nil; let to = phase.map { ((crank - $0) / (2 * .pi)).rounded() * 2 * .pi + $0 } ?? ((crank - .pi / 2) / .pi).rounded() * .pi + .pi / 2; near(&crank, to, 0.35) }
        wheel += i.speed / 0.34 * dt; if crank > 1e4 { crank.formTruncatingRemainder(dividingBy: 2 * .pi) }; if wheel > 1e4 { wheel.formTruncatingRemainder(dividingBy: 2 * .pi) }
        // 16 breaths a minute at rest, 52 near the maximum, deeper as well as faster.
        breath += (16 + 36 * pow(max(0, min(heart, 1)), 1.6)) / 60 * dt
        // Out of the saddle: a real surge, a very steep low-cadence stretch, or a short stretch of the legs on a long climb.
        surge = i.intensity > 1.35 && turning ? surge + dt : max(0, surge - dt * 2); sat += dt; if standLeft > 0 { standLeft -= dt; sat = 0; if !turning { standLeft = 0 } } else if surge > 1.6 || (i.grade > 0.095 && i.cadence < 62 && turning && sat > 25) || (i.grade > 0.05 && turning && sat > 150 && i.intensity > 0.55) { standLeft = surge > 1.6 ? 5 : 7 + 4 * random() }
        let busy = drinkAt != nil || waveAt != nil; near(&stand, standLeft > 0 && !busy ? 1 : 0, 0.32)
        // Hands: low when fast or hard on the flat, on the tops for steady climbing, on the aero bars whenever a triathlete can.
        let want: Hands = stand > 0.3 || busy ? .hoods : bike == .tri ? (i.speed > 6.5 && i.grade < 0.045 && abs(i.bendAhead) < 0.012 ? .aero : .hoods) : i.speed > 13 || (i.intensity > 1.08 && i.grade < 0.03 && i.speed > 8) ? .drops : i.grade > 0.045 && i.intensity < 0.98 && i.speed < 7 ? .tops : .hoods
        handsFor = want == hands ? 0 : handsFor + dt; if handsFor > (busy || stand > 0.3 ? 0 : 2.5) { hands = want; handsFor = 0 }
        near(&drops, hands == .drops ? 1 : 0, 0.28); near(&tops, hands == .tops ? 1 : 0, 0.28); near(&aero, hands == .aero ? 1 : 0, 0.40); near(&tuck, i.speed > 13.5 && !turning ? 1 : 0, 0.6)
        // Lean balances the bend, steering follows it, and the eyes go there first.
        near(&lean, atan(i.speed * i.speed * i.bend / 9.81).clamped(0.62), 0.25); near(&steer, -(i.bend * 1.0).clamped(0.25) + 0.012 * sin(clock * 1.3) / max(i.speed * 0.4, 1), 0.2)
        glanceAt -= dt; if glanceAt < 0 { glanceAt = 35 + 60 * random(); glance = 1.3 + random(); glanceSide = random() < 0.5 ? -1 : 1 }; glance = max(0, glance - dt)
        near(&look, -(i.bendAhead * 16).clamped(0.7) + (glance > 0 && aero < 0.5 ? 0.42 * glanceSide : 0), 0.28); near(&nod, i.intensity > 1.15 ? -0.06 : i.speed > 12 ? 0.02 : 0, 0.8)
        if let d = drinkAt { drinkAt = d + dt / 7.5 >= 1 ? nil : d + dt / 7.5 }; if let w = waveAt { waveAt = w + dt / 2.8 >= 1 ? nil : w + dt / 2.8 }
    }
    /// `lift` is the road's pitch in radians.
    public func pose(id: Int, position: SIMD3<Double>, yaw: Double, lift: Double, speed: Double, fatigue: Double, style: RiderLook) -> RiderPose {
        var p = RiderPose(id: id, position: position, yaw: yaw, pitch: lift, lean: lean - 0.085 * rest, crank: crank, wheel: wheel, style: style); p.stand = stand; p.effort = effort; p.fatigue = fatigue; p.coast = coast; p.tuck = tuck; p.rest = rest; p.brake = brake; p.drops = drops; p.tops = tops; p.aero = aero; p.drink = drinkAt ?? 0; p.wave = waveAt ?? 0; p.steer = steer; p.look = look; p.nod = nod; p.breath = breath; p.breathDepth = 0.6 + 1.9 * heart * heart; p.speed = speed; p.time = clock; return p
    }
}
private extension Double { func clamped(_ m: Double) -> Double { min(max(self, -m), m) } }
