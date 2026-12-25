import Foundation

/// Forward-dynamics model of a rider on a road.
///
/// Speed is integrated from the balance of propulsive and resistive power, so
/// momentum behaves properly over rollers: easing off at the top of a rise does not
/// stop you dead, and starts take effort. The same parameters are sent to the
/// trainer, so what you feel and what you see agree.
public struct RidePhysics: Sendable {
    public static let g = 9.80665

    public var mass: Double
    public var cda: Double
    public var crr: Double
    public var airDensity: Double
    public var drivetrainEfficiency: Double = 0.975
    /// Rotating mass of the wheels expressed as extra linear mass.
    public var wheelInertiaMass: Double = 1.1

    public init(riderKg: Double, heightCm: Double, bikeKg: Double, crr: Double = 0.0040, airDensity: Double = 1.2) {
        mass = riderKg + bikeKg
        self.crr = crr
        self.airDensity = airDensity
        cda = Self.estimateCdA(riderKg: riderKg, heightCm: heightCm)
    }

    public init(profile: RiderProfile) {
        let b = profile.kit.bikeKind, on = profile.bikeMatters
        self.init(riderKg: profile.weightKg, heightCm: profile.heightCm, bikeKg: on ? b.kg : profile.bikeKg, crr: on ? b.rolling : 0.0040)
        if on { cda = max(0.16, cda + b.dragArea) }
    }

    /// Body surface area scaling (Du Bois) anchored at CdA 0.32 m² for a 75 kg,
    /// 178 cm rider on the hoods.
    public static func estimateCdA(riderKg: Double, heightCm: Double) -> Double {
        let bsa = 0.007184 * pow(riderKg, 0.425) * pow(heightCm, 0.725)
        let ref = 0.007184 * pow(75, 0.425) * pow(178, 0.725)
        return 0.32 * bsa / ref
    }

    /// Resistive force in newtons at a speed (m/s) and grade (rise over run).
    /// `draft` scales air resistance: 1 is clean air, about 0.7 is a good wheel.
    public func resistance(speed v: Double, grade: Double, draft: Double = 1, headwind: Double = 0) -> Double {
        let theta = atan(grade)
        let air = v + headwind
        return 0.5 * airDensity * cda * draft * air * abs(air)
            + mass * Self.g * (crr * cos(theta) * (v > 0.01 ? 1 : 0) + sin(theta))
    }

    /// Advance speed by `dt` seconds. Never rolls backwards.
    public func step(speed v0: Double, power: Double, grade: Double, draft: Double = 1,
                     headwind: Double = 0, braking: Double = 0, dt: Double) -> Double {
        var v = max(v0, 0)
        let substeps = max(1, Int((dt / 0.05).rounded(.up)))
        let h = dt / Double(substeps)
        let m = mass + wheelInertiaMass
        for _ in 0..<substeps {
            // Below walking pace P/v blows up; cap at a realistic starting force.
            let drive = min(power * drivetrainEfficiency / max(v, 0.5), 450)
            let force = drive - resistance(speed: v, grade: grade, draft: draft, headwind: headwind) - braking * mass
            v = max(0, v + force / m * h)
        }
        return v
    }

    /// Speed at which `power` exactly balances resistance.
    public func steadySpeed(power: Double, grade: Double, draft: Double = 1) -> Double {
        var lo = 0.0, hi = 40.0
        for _ in 0..<60 {
            let mid = (lo + hi) / 2
            if resistance(speed: mid, grade: grade, draft: draft) * mid < power * drivetrainEfficiency { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }
}

/// How much of the wind you feel given the riders ahead of you.
public enum Drafting {
    /// - Parameter gaps: distances in metres to riders ahead (positive), with their
    ///   lateral offset from you.
    /// - Returns: multiplier on air resistance between 0.64 and 1.
    public static func factor(ahead gaps: [(distance: Double, lateral: Double)]) -> Double {
        var saving = 0.0
        for g in gaps where g.distance > 0.8 && g.distance < 12 {
            let along = g.distance < 2.5 ? 1.0 : max(0, 1 - (g.distance - 2.5) / 9.5)
            let across = max(0, 1 - abs(g.lateral) / 1.4)
            saving = max(saving, 0.30 * along * across)
        }
        // A third rider ahead helps a little more.
        let depth = gaps.filter { $0.distance > 0.8 && $0.distance < 12 && abs($0.lateral) < 1.4 }.count
        return 1 - min(0.36, saving + (depth > 1 && saving > 0 ? 0.06 : 0))
    }
}

/// Gearing for virtual shifting on a single-cog trainer.
public struct VirtualGears: Codable, Equatable, Sendable {
    /// 24 evenly felt steps from an easy climbing gear to a sprint gear.
    public static let ratios: [Double] = (0..<24).map { 0.75 * pow(5.0 / 0.75, Double($0) / 23) }
    /// Ratio of the real chainring and cog on the trainer.
    public var physicalRatio: Double = 34.0 / 14.0
    public var index: Int = 11
    public init() {}
    public var ratio: Double { Self.ratios[index] }
    public mutating func shift(_ by: Int) { index = min(max(index + by, 0), Self.ratios.count - 1) }

    /// The grade to ask the trainer for, so that the force at the pedals matches
    /// riding the virtual gear at the current cadence.
    ///
    /// The trainer's flywheel turns at cadence x physical ratio, while the virtual bike
    /// moves at cadence x virtual ratio. Pedal force is wheel force x ratio, so the
    /// trainer needs `F_road x virtual / physical` at its own wheel speed.
    public func trainerGrade(roadGrade: Double, cadence: Double, physics: RidePhysics, wheelCircumference: Double = 2.1) -> Double {
        let rps = max(cadence, 40) / 60
        let virtualSpeed = rps * ratio * wheelCircumference
        let trainerSpeed = rps * physicalRatio * wheelCircumference
        let wanted = physics.resistance(speed: virtualSpeed, grade: roadGrade) * ratio / physicalRatio
        let withoutGrade = physics.resistance(speed: trainerSpeed, grade: 0)
        let s = (wanted - withoutGrade) / (physics.mass * RidePhysics.g)
        return tan(asin(min(max(s, -0.2), 0.25)))
    }
}
