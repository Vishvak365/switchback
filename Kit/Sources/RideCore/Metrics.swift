import Foundation

/// One second of a ride.
public struct RideSample: Codable, Equatable, Sendable {
    public var t: Double
    public var power: Double
    public var heartRate: Double?
    public var cadence: Double?
    public var speed: Double
    public var distance: Double
    public var elevation: Double
    public var grade: Double
    public var target: Double?
    /// The second power source, when both a trainer and pedals are connected.
    public var altPower: Double?
    /// Left leg share, 0 to 1.
    public var balance: Double?
    public init(t: Double, power: Double, heartRate: Double? = nil, cadence: Double? = nil, speed: Double = 0, distance: Double = 0,
                elevation: Double = 0, grade: Double = 0, target: Double? = nil, altPower: Double? = nil, balance: Double? = nil) {
        self.t = t; self.power = power; self.heartRate = heartRate; self.cadence = cadence; self.speed = speed; self.distance = distance
        self.elevation = elevation; self.grade = grade; self.target = target; self.altPower = altPower; self.balance = balance
    }
}

/// Running totals, updated once a second in constant time.
public struct LiveMetrics: Sendable {
    public let ftp: Double, wPrime: Double
    public private(set) var seconds = 0
    public private(set) var kilojoules = 0.0
    public private(set) var ascent = 0.0
    public private(set) var wBalance: Double
    public private(set) var powerZoneSeconds = [Double](repeating: 0, count: 7)
    public private(set) var hrZoneSeconds = [Double](repeating: 0, count: 6)
    public private(set) var maxPower = 0.0, maxHR = 0.0
    private var ring = [Double](repeating: 0, count: 30)
    private var ringSum = 0.0, fourth = 0.0, fourthN = 0
    private var powerSum = 0.0, hrSum = 0.0, hrN = 0, cadSum = 0.0, cadN = 0
    private var lastElevation: Double?
    private let hrZones: HeartRateZones

    public init(profile: RiderProfile) {
        let profile = profile.sound; ftp = profile.ftp; wPrime = profile.wPrime; wBalance = profile.wPrime; hrZones = .init(profile)
    }

    public mutating func add(_ s: RideSample) {
        let s = s.sound
        let i = seconds % 30
        ringSum += s.power - ring[i]; ring[i] = s.power
        seconds += 1
        if seconds >= 30 { fourth += pow(max(ringSum, 0) / 30, 4); fourthN += 1 }
        powerSum += s.power
        kilojoules += s.power / 1000
        maxPower = max(maxPower, s.power)
        powerZoneSeconds[PowerZone.zone(watts: s.power, ftp: ftp).rawValue - 1] += 1
        if let h = s.heartRate, h > 0 { hrSum += h; hrN += 1; maxHR = max(maxHR, h); hrZoneSeconds[hrZones.zone(h)] += 1 }
        if let c = s.cadence, c > 0 { cadSum += c; cadN += 1 }
        if let e = lastElevation { ascent += max(0, s.elevation - e) }
        lastElevation = s.elevation
        // Skiba's differential W' balance.
        if s.power > ftp { wBalance -= s.power - ftp } else { wBalance += (ftp - s.power) * (wPrime - wBalance) / wPrime }
        wBalance = min(max(wBalance, -wPrime * 0.5), wPrime)
    }

    public var averagePower: Double { seconds > 0 ? powerSum / Double(seconds) : 0 }
    public var averageHR: Double? { hrN > 0 ? hrSum / Double(hrN) : nil }
    public var averageCadence: Double? { cadN > 0 ? cadSum / Double(cadN) : nil }
    public var normalizedPower: Double { fourthN > 0 ? pow(fourth / Double(fourthN), 0.25) : averagePower }
    public var intensityFactor: Double { normalizedPower / max(ftp, 1) }
    public var tss: Double { Double(seconds) * normalizedPower * intensityFactor / (max(ftp, 1) * 36) }
    public var wBalanceFraction: Double { max(0, wBalance / wPrime) }
}

public enum Analysis {
    public static let curveDurations = [5, 15, 30, 60, 120, 300, 600, 1200, 1800, 3600]

    /// Best average power for each duration.
    public static func powerCurve(_ power: [Double], durations: [Int] = curveDurations) -> [Int: Double] {
        var prefix = [0.0]; prefix.reserveCapacity(power.count + 1)
        for p in power { prefix.append(prefix.last! + p) }
        var out: [Int: Double] = [:]
        for d in durations where power.count >= d {
            var best = 0.0
            for i in d..<prefix.count { best = max(best, prefix[i] - prefix[i - d]) }
            out[d] = best / Double(d)
        }
        return out
    }

    /// Fall in power-to-heart-rate ratio from the first half to the second, percent.
    /// Under about 5 % suggests good aerobic endurance.
    public static func decoupling(_ s: [RideSample]) -> Double? {
        let v = s.filter { ($0.heartRate ?? 0) > 60 && $0.power > 30 }
        guard v.count > 1200 else { return nil }
        func ratio(_ a: ArraySlice<RideSample>) -> Double {
            a.reduce(0) { $0 + $1.power } / a.reduce(0) { $0 + ($1.heartRate ?? 0) }
        }
        let h = v.count / 2
        let a = ratio(v[..<h]), b = ratio(v[h...])
        return a > 0 && b.isFinite ? (a - b) / a * 100 : nil
    }

    /// FTP estimate: the best of 95 % of 20 min, 75 % of a 1 min ramp peak is handled
    /// by the ramp test itself.
    public static func estimatedFTP(curve: [Int: Double]) -> Double? {
        if let h = curve[3600] { return max(h, (curve[1200] ?? 0) * 0.95) }
        return curve[1200].map { $0 * 0.95 }
    }

    /// Fitness (42 day) and fatigue (7 day) averages of daily stress.
    public static func trainingLoad(daily: [Double], startFitness: Double = 0, startFatigue: Double = 0) -> [(fitness: Double, fatigue: Double)] {
        var c = startFitness, a = startFatigue
        return daily.map { c += ($0 - c) * (1 - exp(-1.0 / 42)); a += ($0 - a) * (1 - exp(-1.0 / 7)); return (c, a) }
    }
}
