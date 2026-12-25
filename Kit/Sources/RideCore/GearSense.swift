import Foundation

/// Works out which real gear you are in from wheel speed and cadence. No link to the shifters is needed, so it works with
/// SRAM AXS, Di2, cable gears, anything. SRAM does not let other apps change gear, so this reads and never shifts.
public struct GearSense: Sendable {
    public struct Gear: Equatable, Sendable { public var ring: Int, cog: Int; public var ratio: Double { Double(ring) / Double(cog) }; public var text: String { "\(ring)×\(cog)" } }
    public var rings: [Int], cogs: [Int], rollout: Double
    public private(set) var gear: Gear?
    private var candidate: Gear?, held = 0.0, ratio: Double?
    /// - Parameter rollout: metres per wheel turn that the trainer assumes.
    public init(rings: [Int] = [48, 35], cogs: [Int] = [10, 11, 12, 13, 14, 15, 17, 19, 21, 24, 28, 36], rollout: Double = 2.1) { self.rings = rings; self.cogs = cogs; self.rollout = rollout }
    public mutating func update(speedKph: Double?, cadence: Double?, dt: Double) {
        // While coasting the wheel says nothing about the gear.
        guard let v = speedKph, let c = cadence, c > 45, v > 6 else { held = 0; return }
        let now = v / 3.6 / rollout / (c / 60); ratio = ratio.map { abs(now - $0) > $0 * 0.09 ? now : $0 + (now - $0) * min(1, dt / 0.8) } ?? now
        // Two gears can share a ratio: prefer the ring you are on, then the straighter chain.
        let all = rings.flatMap { r in cogs.map { Gear(ring: r, cog: $0) } }
        guard let best = all.min(by: { score($0) < score($1) }), abs(best.ratio / ratio! - 1) < 0.06 else { held = 0; return }
        if best == candidate { held += dt } else { candidate = best; held = 0 }
        if held >= 0.7 { gear = best }
    }
    private func score(_ g: Gear) -> Double { abs(log(g.ratio / ratio!)) + (gear.map { $0.ring == g.ring ? 0 : 0.018 } ?? 0) + abs(Double(cogs.firstIndex(of: g.cog)!) / Double(cogs.count) - (g.ring == rings.max() ? 0.35 : 0.7)) * 0.004 }
}
