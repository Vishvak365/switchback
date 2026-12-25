import Foundation
import RideCore

/// A trainer, strap and rider made of software. It speaks the same bytes as a real
/// one, so the whole path from packet to resistance can be tested, and the app can be
/// tried with no hardware.
@MainActor public final class SimulatedTrainer: GATTLink {
    public let id = "simulated", name = "Simulated trainer", isWireless = false
    public var onReady: (([String: Set<String>]) -> Void)?
    public var onValue: ((String, Data) -> Void)?
    public var onDisconnect: ((String?) -> Void)?

    /// What the rider is trying to do. In ERG the trainer decides the power.
    public var effort = 150.0, cadence = 88.0
    public private(set) var power = 0.0, heartRate = 62.0
    public private(set) var ergTarget: Double?, grade = 0.0
    public private(set) var writes: [Data] = []
    /// Seconds before a request is confirmed.
    public var replyDelay = 0.0
    public var mute = false
    /// Off gives clean numbers for tests. On behaves like a person: legs that are never quite even, a cadence that wanders, a heart that lags and drifts.
    public var lively = false
    private var rng = SplitMix64(seed: 77), wander = 0.0, jitter = 0.0, spin = 0.0, effortSlow = 0.0, beat = 0.0
    public func set(heart: Double) { heartRate = heart; effortSlow = max((heart - profile.restHR - 8) / max(profile.maxHR - profile.restHR, 1) / 0.82, 0) }
    private func gauss() -> Double { (rng.unit() + rng.unit() + rng.unit() + rng.unit() - 2) * 1.73 }
    private let profile: RiderProfile
    private var connected = false, controlled = false, time = 0.0, nextBike = 0.0, nextHeart = 0.0
    private var replies: [(at: Double, data: Data)] = []

    public init(profile: RiderProfile) { self.profile = profile; heartRate = profile.restHR + 8 }

    public func connect() {
        connected = true
        onReady?([GATT.fitnessMachine: [GATT.indoorBikeData, GATT.machineControlPoint, GATT.machineStatus], GATT.heartRate: [GATT.heartRateMeasurement]])
    }
    public func disconnect() { connected = false; controlled = false }
    /// The radio link breaks.
    public func drop() { disconnect(); onDisconnect?("lost") }
    /// Another app takes over.
    public func stealControl() { controlled = false; ergTarget = nil; onValue?(GATT.machineStatus, Data([0xFF])) }

    public func write(_ data: Data, to ch: String, withResponse: Bool) {
        guard connected, ch == GATT.machineControlPoint, let op = data.first else { return }
        writes.append(data)
        let b = [UInt8](data); func s16(_ i: Int) -> Int { Int(Int16(bitPattern: UInt16(b[i]) | UInt16(b[i + 1]) << 8)) }
        var result: UInt8 = 1
        if op == 0 { controlled = true } else if !controlled { result = 5 } else {
            switch op {
            case 0x05 where b.count >= 3: ergTarget = Double(s16(1))
            case 0x11 where b.count >= 5: grade = Double(s16(3)) / 10_000; ergTarget = nil
            case 0x07: break
            default: result = 2
            }
        }
        replies.append((time + replyDelay, Data([0x80, op, result])))
        if replyDelay == 0 { flush() }
    }
    private func flush() { while let r = replies.first, r.at <= time { replies.removeFirst(); if connected { onValue?(GATT.machineControlPoint, r.data) } } }

    public func advance(_ dt: Double) {
        time += dt; flush()
        let goal = cadence < 20 ? 0 : ergTarget ?? effort
        power += (goal - power) * min(1, dt / 0.6)
        if lively { live(dt); guard connected, !mute else { return }; send(power <= 3 ? 0 : power * (1 + wander + jitter), cadence < 20 ? 0 : cadence + spin, heartRate + beat); return }
        let share = min(power / max(profile.ftp, 1), 1.25)
        heartRate += (profile.restHR + 8 + (profile.maxHR - profile.restHR) * 0.82 * share - heartRate) * min(1, dt / 45)
        guard connected, !mute else { return }; send(power, cadence, heartRate)
    }
    private func live(_ dt: Double) {
        // Slow surges over several seconds, quick unevenness from stroke to stroke.
        wander += -wander * dt / 5 + gauss() * 0.020 * (2 * dt / 5).squareRoot(); jitter += -jitter * dt / 0.5 + gauss() * 0.020 * (2 * dt / 0.5).squareRoot(); spin += -spin * dt / 6 + gauss() * 1.6 * (2 * dt / 6).squareRoot(); beat += -beat * dt / 4 + gauss() * 0.7 * (2 * dt / 4).squareRoot()
        let share = min(power / max(profile.ftp, 1), 1.3); effortSlow += (share - effortSlow) * min(1, dt / 18); let goal = profile.restHR + 10 + (profile.maxHR - profile.restHR) * 0.80 * effortSlow + min(time / 60, 60) * 0.09; heartRate += (goal - heartRate) * min(1, dt / (goal > heartRate ? 32 : 46))
    }
    private func send(_ power: Double, _ cadence: Double, _ heartRate: Double) {
        if time >= nextBike {
            nextBike = time + 0.25
            let c = UInt16(max(cadence, 0) * 2), w = UInt16(bitPattern: Int16(max(power, 0).rounded()))
            onValue?(GATT.indoorBikeData, Data([0x44, 0, 0, 0, UInt8(c & 0xFF), UInt8(c >> 8), UInt8(w & 0xFF), UInt8(w >> 8)]))
        }
        if time >= nextHeart { nextHeart = time + 1; onValue?(GATT.heartRateMeasurement, Data([0b110, UInt8(min(max(heartRate, 0), 255))])) }
    }
}
