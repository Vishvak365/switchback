import Foundation

/// Decides the watts to ask of the trainer, given what the workout wants and what the
/// rider is doing.
///
/// Three problems with ordinary ERG mode are handled here:
///
/// 1. **Coming back.** After a stop, a pause or a mode change the load always starts
///    easy and climbs to the target over a few seconds. It never waits for you to hit
///    some wattage first, so a 150 W target returns at 150 W, not after a 300 W push.
/// 2. **The spiral of death.** At a fixed power, slowing down makes the pedals heavier,
///    which slows you further. When cadence falls out of its comfortable range the
///    controller eases torque off, and hands it back as your legs come round.
/// 3. **Stops.** When you stop pedalling the load drops at once, so the first stroke
///    back is light.
public struct ErgController: Sendable {
    public struct Config: Sendable {
        /// Load on the first stroke back, as a fraction of target, with a ceiling.
        public var restartFraction = 0.45
        public var restartCeiling = 90.0
        /// Seconds from restart to full target.
        public var rampSeconds = 6.0
        public var stopCadence = 25.0
        public var floorWatts = 40.0
        /// Below this fraction of your usual cadence, torque is held rather than power.
        public var protectFraction = 0.82
        public init() {}
    }
    public enum Phase: String, Sendable { case off, waiting, ramping, holding, easing }

    public var config = Config()
    public private(set) var phase: Phase = .off
    public private(set) var output = 0.0
    /// The cadence this rider settles at, learned while they hold the target.
    public private(set) var usualCadence = 85.0
    private var ramp = 0.0
    private var protection = 1.0
    private var lastCadence = 0.0
    private var steadiness = 0.0
    private var settledLow = 0.0
    private var rescuing = false

    public init() {}

    /// Turn ERG on, or restart it. Always succeeds, at any cadence or power.
    public mutating func engage() { phase = .waiting; ramp = 0; protection = 1; rescuing = false; settledLow = 0 }
    public mutating func disengage() { phase = .off; output = 0; ramp = 0 }

    /// Tell the controller about a planned cadence so that low-cadence work isn't eased.
    public mutating func expect(cadence: Double) { usualCadence = cadence }

    /// - Parameter cadence: nil when no sensor reports cadence; protection is then off
    ///   and `pedalling` alone decides whether to load up.
    /// - Returns: watts to send, or nil when ERG is off.
    public mutating func update(target: Double, cadence: Double?, power: Double, dt: Double) -> Double? {
        guard phase != .off else { return nil }
        let pedalling = cadence.map { $0 >= config.stopCadence } ?? (power > 15)
        guard pedalling else {
            phase = .waiting
            ramp = 0
            protection = 1
            rescuing = false
            output = max(config.floorWatts, min(target * config.restartFraction, config.restartCeiling))
            output = min(output, max(target, config.floorWatts))
            return output
        }
        ramp = min(1, ramp + dt / config.rampSeconds)

        var wantedProtection = 1.0
        if let cadence, ramp >= 1 {
            steadiness += (abs(cadence - lastCadence) / dt - steadiness) * min(1, dt / 1.5)
            let chosen = steadiness < 1.5 && cadence > 45
            if cadence < usualCadence * config.protectFraction { rescuing = true }
            // Full load returns only once cadence has, or the legs just stall again.
            if cadence > usualCadence * 0.98 { rescuing = false }
            if rescuing {
                // Give back slightly less torque than at the usual cadence, so that the
                // legs that were turning the pedals a moment ago can speed up again.
                wantedProtection = max(0.3, cadence / usualCadence * 0.88)
                // Slow but steady is a choice, not a stall: learn it and restore full power.
                if chosen { settledLow += dt } else { settledLow = 0 }
                if settledLow > 5 { usualCadence += (cadence - usualCadence) * min(1, dt / 2) }
            } else {
                settledLow = 0
                if chosen, cadence < 115 { usualCadence += (cadence - usualCadence) * min(1, dt / 20) }
            }
        }
        lastCadence = cadence ?? 0
        // Ease quickly, restore gently.
        let rate = wantedProtection < protection ? dt / 0.8 : dt / 4
        protection += min(max(wantedProtection - protection, -rate), rate)

        let start = min(target * config.restartFraction, config.restartCeiling)
        let shaped = start + (target - start) * smoothstep(ramp)
        output = max(shaped * protection, min(config.floorWatts, target))
        phase = ramp < 1 ? .ramping : (protection < 0.985 ? .easing : .holding)
        return output
    }

    private func smoothstep(_ x: Double) -> Double { x * x * (3 - 2 * x) }
}

/// Picks virtual gears to hold a comfortable cadence.
public struct AutoShifter: Codable, Equatable, Sendable {
    public var preferredCadence: Double = 85
    public var tolerance: Double = 9
    private var outside = 0.0
    private var cooldown = 0.0
    public init() {}

    /// Returns -1, 0 or +1.
    public mutating func update(cadence: Double?, dt: Double) -> Int {
        cooldown = max(0, cooldown - dt)
        guard let cadence, cadence > 30 else { outside = 0; return 0 }
        let e = cadence - preferredCadence
        guard abs(e) > tolerance else { outside = 0; return 0 }
        // Bigger misses act sooner.
        outside += dt * (abs(e) > tolerance * 2 ? 2.5 : 1)
        guard outside > 1.2, cooldown == 0 else { return 0 }
        outside = 0; cooldown = 1.2
        return e > 0 ? 1 : -1
    }
}

/// Keeps a trainer in ERG agreeing with a separate power meter such as pedals.
public struct PowerMatch: Sendable {
    public private(set) var offset = 0.0
    private var settled = 0.0
    private var lastTarget = 0.0
    public init() {}
    public mutating func setpoint(target: Double, meter: Double?, dt: Double) -> Double {
        if abs(target - lastTarget) > 8 { settled = 0; lastTarget = target }
        settled += dt
        if let meter, meter > 20, settled > 8 {
            let limit = max(target * 0.15, 10)
            offset = min(max(offset + (target - meter) * dt / 25, -limit), limit)
        }
        return max(target + offset, 0)
    }
}
