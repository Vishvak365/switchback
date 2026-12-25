import Foundation

public enum UnitSystem: String, Codable, CaseIterable, Sendable { case metric, imperial }

/// Everything that depends on who is riding.
public struct RiderProfile: Codable, Equatable, Sendable {
    public var name: String = "Rider"
    public var weightKg: Double = 75
    public var heightCm: Double = 178
    public var bikeKg: Double = 8
    public var ftp: Double = 200
    /// Work available above FTP, in joules.
    public var wPrime: Double = 18_000
    public var maxHR: Double = 190
    public var restHR: Double = 60
    public var units: UnitSystem = .metric
    public var kit: KitStyle = .init()
    /// Let the chosen bike change weight and drag. Off gives everyone the same bike.
    public var bikeMatters = true

    public init() {}

    public var wattsPerKg: Double { ftp / max(weightKg, 1) }
}

/// Coggan power zones, as fractions of FTP.
public enum PowerZone: Int, CaseIterable, Codable, Sendable {
    case recovery = 1, endurance, tempo, threshold, vo2max, anaerobic, neuromuscular

    public static func zone(watts: Double, ftp: Double) -> PowerZone {
        let f = watts / max(ftp, 1)
        switch f {
        case ..<0.56: return .recovery
        case ..<0.76: return .endurance
        case ..<0.91: return .tempo
        case ..<1.06: return .threshold
        case ..<1.21: return .vo2max
        case ..<1.51: return .anaerobic
        default: return .neuromuscular
        }
    }

    /// Lower bound as a fraction of FTP.
    public var lowerBound: Double { [0, 0.56, 0.76, 0.91, 1.06, 1.21, 1.51][rawValue - 1] }
    public var name: String {
        ["Recovery", "Endurance", "Tempo", "Threshold", "VO2 max", "Anaerobic", "Sprint"][rawValue - 1]
    }
}

/// Five heart-rate zones by heart-rate reserve (Karvonen).
public struct HeartRateZones: Sendable {
    public let rest: Double, max: Double
    public init(rest: Double, max: Double) { self.rest = rest; self.max = Swift.max(max, rest + 1) }
    public init(_ p: RiderProfile) { self.init(rest: p.restHR, max: p.maxHR) }

    public static let floors: [Double] = [0.50, 0.60, 0.70, 0.80, 0.90]
    public func bpm(reserve f: Double) -> Double { rest + (max - rest) * f }
    /// 0 means below zone 1.
    public func zone(_ bpm: Double) -> Int {
        let f = (bpm - rest) / (max - rest)
        return Self.floors.lastIndex { f >= $0 }.map { $0 + 1 } ?? 0
    }
    public func range(_ zone: Int) -> ClosedRange<Double> {
        let i = Swift.min(Swift.max(zone, 1), 5) - 1
        return bpm(reserve: Self.floors[i])...bpm(reserve: i == 4 ? 1 : Self.floors[i + 1])
    }
}
