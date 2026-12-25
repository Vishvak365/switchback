import Foundation

/// The built-in workouts. IDs are stable so that history can refer to them.
public enum WorkoutLibrary {
    private static func p(_ min: Double, _ f: Double, _ cad: Int? = nil, _ note: String? = nil) -> WorkoutStep { .init(min * 60, .power(f), cadence: cad, note: note) }
    private static func r(_ min: Double, _ a: Double, _ b: Double, _ note: String? = nil) -> WorkoutStep { .init(min * 60, .ramp(from: a, to: b), note: note) }
    private static func hr(_ min: Double, _ lo: Double, _ hi: Double, _ note: String? = nil) -> WorkoutStep { .init(min * 60, .heartRate(low: lo, high: hi), note: note) }
    private static func w(_ id: String, _ name: String, _ c: WorkoutCategory, _ s: String, _ b: [WorkoutBlock]) -> Workout { .init(id: id, name: name, summary: s, category: c, blocks: b) }
    private static func one(_ s: WorkoutStep...) -> WorkoutBlock { .init(s) }
    private static func x(_ n: Int, _ s: WorkoutStep...) -> WorkoutBlock { .init(s, repeats: n) }
    private static let warm = one(r(8, 0.45, 0.72, "Ease in. Let your legs come to you."), p(2, 0.60))
    private static let cool = one(r(6, 0.60, 0.40, "Spin it out."))

    public static let all: [Workout] = [
        w("recovery-30", "Easy Thirty", .recovery, "Half an hour of light pedalling. It should feel too easy.", [one(r(5, 0.40, 0.52), p(20, 0.52, 90), r(5, 0.50, 0.40))]),
        w("recovery-spin", "Loose Legs", .recovery, "Easy riding with short high-cadence spins to freshen up.", [one(r(6, 0.40, 0.52)), x(6, p(1, 0.55, 105, "Quick feet, light pressure."), p(3, 0.50, 88)), one(r(5, 0.50, 0.40))]),

        w("endurance-45", "Steady 45", .endurance, "A compact aerobic ride at a pace you can talk through.", [one(r(6, 0.45, 0.65), p(34, 0.67, nil, "Breathe through your nose if you can."), r(5, 0.60, 0.42))]),
        w("endurance-60", "Long Road 60", .endurance, "An hour of base, with small changes to keep it interesting.", [one(r(7, 0.45, 0.64)), x(4, p(7, 0.66), p(3, 0.72), p(2, 0.62, 100, "Spin a little faster.")), one(r(5, 0.60, 0.42))]),
        w("endurance-90", "Ninety Easy Miles", .endurance, "Longer base work that drifts up toward tempo by the end.", [one(r(10, 0.45, 0.63)), x(3, p(15, 0.66), p(5, 0.74), p(3, 0.58)), one(r(11, 0.66, 0.42))]),

        w("hr-z2-45", "Zone 2 by Heart, 45", .heartRate, "Power follows your heart rate, so you stay in zone 2 however tired or hot you are.", [one(r(8, 0.42, 0.60, "Warm up. Heart-rate control starts next."), hr(32, 0.60, 0.70, "Just pedal. The watts will look after themselves."), r(5, 0.52, 0.40))]),
        w("hr-z2-75", "Zone 2 by Heart, 75", .heartRate, "The same idea for a longer aerobic session.", [one(r(8, 0.42, 0.60), hr(61, 0.60, 0.70, "Drink every ten minutes."), r(6, 0.52, 0.40))]),
        w("hr-tempo", "Tempo by Heart", .heartRate, "Three blocks in zone 3, with easy zone 1 riding between.", [one(r(8, 0.45, 0.65)), x(3, hr(10, 0.70, 0.80, "Settle into zone 3."), hr(4, 0.50, 0.60, "Let it come down.")), one(r(5, 0.52, 0.40))]),
        w("hr-threshold", "Threshold by Heart", .heartRate, "Four blocks in zone 4. Heart rate takes a couple of minutes to arrive; be patient.", [warm, x(4, hr(7, 0.80, 0.90, "It builds. Don't chase it."), hr(4, 0.50, 0.62)), cool]),

        w("tempo-3x10", "Tempo Trio", .tempo, "Three ten-minute blocks at a firm, sustainable pace.", [warm, x(3, p(10, 0.83, 88), p(4, 0.55)), cool]),
        w("ss-3x12", "Sweet Spot 3 x 12", .tempo, "A lot of training for the time, just below threshold.", [warm, x(3, p(12, 0.90, 90, "Hard, but you could say a sentence."), p(4, 0.55)), cool]),
        w("ss-overunder-lite", "Sweet Spot Waves", .tempo, "Rolling between tempo and sweet spot without stopping.", [warm, x(2, p(3, 0.85), p(3, 0.93), p(3, 0.85), p(3, 0.93), p(5, 0.55)), cool]),
        w("tempo-lowcad", "Big Gear Tempo", .tempo, "Low-cadence strength work. Stay seated and keep your hips still.", [warm, x(5, p(5, 0.82, 60, "Slow and strong."), p(3, 0.55, 95)), cool]),

        w("th-2x20", "Two Twenties", .threshold, "The classic. Two long efforts just under threshold.", [warm, x(2, p(20, 0.95, 90, "Find a rhythm you can keep."), p(6, 0.50)), cool]),
        w("th-4x8", "Four by Eight", .threshold, "Slightly over threshold, with enough rest to keep the quality up.", [warm, x(4, p(8, 1.02, 92), p(4, 0.50)), cool]),
        w("th-overunders", "Over-Unders", .threshold, "Surges just over threshold, recovering just under it.", [warm, x(3, p(2, 0.95), p(1, 1.08), p(2, 0.95), p(1, 1.08), p(2, 0.95), p(1, 1.08), p(5, 0.50)), cool]),

        w("vo2-4x4", "Norwegian 4 x 4", .vo2, "Four minutes hard, three easy, four times.", [warm, x(4, p(4, 1.12, 95, "Breathe deep and keep turning."), p(3, 0.55)), cool]),
        w("vo2-3030", "Thirty-Thirties", .vo2, "Three sets of short, sharp repeats that add up fast.", [warm, x(3, p(0.5, 1.20, 100), p(0.5, 0.50), p(0.5, 1.20, 100), p(0.5, 0.50), p(0.5, 1.20, 100), p(0.5, 0.50), p(0.5, 1.20, 100), p(0.5, 0.50), p(0.5, 1.20, 100), p(0.5, 0.50), p(0.5, 1.20, 100), p(4, 0.50)), cool]),
        w("vo2-5x3", "Five by Three", .vo2, "Three-minute efforts at a very hard pace.", [warm, x(5, p(3, 1.16, 95), p(3, 0.50)), cool]),

        w("sprint-8x15", "Eight Kicks", .sprint, "Short sprints on an open road. ERG steps aside so you can go as hard as you like.", [warm, x(8, .init(15, .free, cadence: 110, note: "Go!"), p(2.75, 0.50)), cool]),
        w("sprint-anaerobic", "One-Minute Club", .sprint, "One minute well over threshold, with full recovery.", [warm, x(6, p(1, 1.40, 100, "One minute. That's all."), p(4, 0.48)), cool]),

        w("race-703-steady", "70.3 Race Pace", .race, "Long blocks at half-distance race effort. Practise your position and your fuelling.", [warm, x(3, p(18, 0.80, 88, "Race position. Take a drink and some carbs."), p(3, 0.58)), cool]),
        w("race-703-surges", "70.3 Rollers", .race, "Race pace with short climbs, as on a rolling course.", [warm, x(5, p(6, 0.78), p(1.5, 0.95, 78, "Over the top, then straight back to pace."), p(2, 0.70)), cool]),
        w("race-brick", "Brick Primer", .race, "Finish at a quick cadence so you can run straight off the bike.", [warm, one(p(20, 0.78, 88), p(5, 0.85), p(8, 0.76, 95, "Lift the cadence. Your legs run next."), p(3, 0.60, 100))]),

        w("test-ramp", "Ramp Test", .test, "One minute a step until you can't. Your FTP is 75 % of your best minute.", [one(p(5, 0.45, nil, "Easy. Save everything.")), .init((0..<20).map { p(1, 0.52 + 0.06 * Double($0), 90) }), one(p(5, 0.40))]),
        w("test-20", "20-Minute Test", .test, "Ride as hard as you can hold for twenty minutes. FTP is 95 % of your average.", [warm, one(p(5, 1.05, nil, "Open the legs."), p(8, 0.50), .init(1200, .free, note: "Start a touch easier than you want to."), r(8, 0.55, 0.40))]),
    ]

    public static func find(_ id: String) -> Workout? { all.first { $0.id == id } }

    /// Builds a session to fit the time available.
    public static func make(minutes: Double, focus: WorkoutCategory, variation: UInt64 = 0) -> Workout {
        var rng = SplitMix64(seed: variation &* 0x9E37 &+ UInt64(minutes) &+ UInt64(focus.hashValueStable))
        let warmMin = min(10, max(4, minutes * 0.16)), coolMin = min(8, max(3, minutes * 0.10))
        let main = max(minutes - warmMin - coolMin, 5)
        var body: [WorkoutBlock]
        func sets(_ on: Double, _ off: Double, _ pOn: Double, _ pOff: Double, _ cad: Int?) -> [WorkoutBlock] {
            let n = max(1, Int(((main + off) / (on + off)).rounded(.down)))
            let used = Double(n) * on + Double(n - 1) * off
            var b = n > 1 ? [WorkoutBlock([p(on, pOn, cad), p(off, pOff)], repeats: n - 1), one(p(on, pOn, cad))] : [one(p(on, pOn, cad))]
            if main - used >= 1 { b.append(one(p(main - used, 0.62))) }
            return b
        }
        switch focus {
        case .recovery: body = [one(p(main, 0.52, 90))]
        case .heartRate: body = [one(hr(main, 0.60, 0.70))]
        case .tempo: body = Bool.random(using: &rng) ? sets(min(12, main / 2), 4, 0.88, 0.55, 90) : sets(8, 2.5, 0.90, 0.58, 88)
        case .threshold: body = Bool.random(using: &rng) ? sets(8, 4, 1.0, 0.52, 92) : sets(10, 5, 0.97, 0.52, 90)
        case .vo2: body = [sets(4, 3, 1.11, 0.52, 95), sets(3, 3, 1.15, 0.50, 95), sets(2, 2, 1.19, 0.50, 98)].randomElement(using: &rng)!
        case .sprint: body = sets(0.5, 3.5, 1.6, 0.50, 110)
        case .race: body = sets(min(15, main / 2), 3, 0.80, 0.60, 88)
        default:
            let n = max(1, Int(main / 12))
            body = [.init([p(main / Double(n) * 0.7, 0.66), p(main / Double(n) * 0.2, 0.73), p(main / Double(n) * 0.1, 0.60, 100)], repeats: n)]
        }
        body.insert(one(r(warmMin, 0.45, 0.65)), at: 0)
        body.append(one(r(coolMin, 0.58, 0.40)))
        return Workout(name: "\(Int(minutes)) min \(focus.spoken)", summary: "Made for the time you have.", category: focus, blocks: body)
    }
}

extension WorkoutCategory { var hashValueStable: Int { WorkoutCategory.allCases.firstIndex(of: self) ?? 0 } }

/// Small, fast and identical on every machine, so shared seeds give shared worlds.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    public var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    public mutating func unit() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
    public mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
}
